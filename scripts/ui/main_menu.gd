extends Node3D

const VisualBuilder = preload("res://scripts/visuals/racer_visual_builder.gd")
const Props = preload("res://scripts/race/world_props_builder.gd")
const TouchControlsScript = preload("res://scripts/ui/touch_controls.gd")

const COL_NAVY := Color(0.08, 0.17, 0.30)
const COL_MUTED := Color(0.30, 0.40, 0.52)
const COL_CARD := Color(0.98, 0.97, 0.93, 0.96)
const COL_CARD_BORDER := Color(0.84, 0.80, 0.70)
const COL_GOLD := Color(1.0, 0.78, 0.14)
const COL_GOLD_DARK := Color(0.86, 0.54, 0.05)
const COL_OCEAN := Color(0.10, 0.56, 0.84)
const COL_OCEAN_DARK := Color(0.06, 0.38, 0.62)

var _preview_holder: Node3D
var _preview_parts: Dictionary = {}
var _preview_time: float = 0.0
var _preview_blink: float = 2.0

var _duck_name_lbl: Label
var _duck_desc_lbl: Label
var _duck_special_badge: Label
var _duck_special_desc: Label

var _boat_name_lbl: Label
var _boat_desc_lbl: Label
var _speed_pips: Array[Panel] = []
var _accel_pips: Array[Panel] = []
var _handling_pips: Array[Panel] = []

var _track_name_lbl: Label
var _track_tag_lbl: Label
var _track_desc_lbl: Label

var _diff_buttons: Array[Button] = []
var _ai_desc_lbl: Label
var _bottom_action_row: HBoxContainer

# Online Multiplayer Lobby UI
var _mp_panel: PanelContainer
var _mp_setup_box: VBoxContainer
var _mp_lobby_box: VBoxContainer
var _mp_name_edit: LineEdit
var _mp_code_edit: LineEdit
var _mp_status_lbl: Label
var _mp_room_code_lbl: Label
var _mp_copy_btn: Button
var _mp_players_lbl: Label
var _mp_ai_minus_btn: Button
var _mp_ai_plus_btn: Button
var _mp_ai_count_lbl: Label
var _mp_ready_btn: Button
var _mp_start_race_btn: Button
var _mp_wait_lbl: Label
var _mp_turn_box: VBoxContainer
var _mp_turn_url_edit: LineEdit
var _mp_turn_user_edit: LineEdit
var _mp_turn_pass_edit: LineEdit


func _ready() -> void:
	_build_3d_preview_stage()
	_build_menu_ui()
	_connect_network_signals()
	_refresh_all()
	if NetworkManager.is_multiplayer:
		_open_mp_panel()
		_refresh_mp_ui()


func _exit_tree() -> void:
	if NetworkManager.room_created.is_connected(_on_net_room_created):
		NetworkManager.room_created.disconnect(_on_net_room_created)
	if NetworkManager.connection_status_changed.is_connected(_on_net_status_changed):
		NetworkManager.connection_status_changed.disconnect(_on_net_status_changed)
	if NetworkManager.lobby_updated.is_connected(_on_net_lobby_updated):
		NetworkManager.lobby_updated.disconnect(_on_net_lobby_updated)
	if NetworkManager.race_starting.is_connected(_on_net_race_starting):
		NetworkManager.race_starting.disconnect(_on_net_race_starting)
	if NetworkManager.connection_failed.is_connected(_on_net_connection_failed):
		NetworkManager.connection_failed.disconnect(_on_net_connection_failed)
	if NetworkManager.host_disconnected.is_connected(_on_net_host_disconnected):
		NetworkManager.host_disconnected.disconnect(_on_net_host_disconnected)


func _unhandled_input(event: InputEvent) -> void:
	if _mp_panel and _mp_panel.visible:
		return
	if event.is_action_pressed("ui_accept"):
		_on_start_pressed()


func _process(delta: float) -> void:
	_preview_time += delta
	_preview_blink -= delta
	if _preview_blink <= -0.12:
		_preview_blink = randf_range(2.2, 4.5)

	if _preview_holder:
		_preview_holder.rotate_y(delta * 0.48)
		_preview_holder.position.y = sin(_preview_time * 3.0) * 0.10

	if not _preview_parts.is_empty():
		var prop: Node3D = _preview_parts.get("propeller")
		if prop and is_instance_valid(prop):
			prop.rotate_z(delta * 8.0)

		var body: Node3D = _preview_parts.get("body_pivot")
		if body and is_instance_valid(body):
			body.position.y = absf(sin(_preview_time * 4.5)) * 0.08
			body.rotation.z = sin(_preview_time * 2.2) * 0.08

		var head: Node3D = _preview_parts.get("head_pivot")
		if head and is_instance_valid(head):
			head.rotation.y = sin(_preview_time * 1.6) * 0.34
			head.rotation.z = cos(_preview_time * 1.6) * 0.10
			head.rotation.x = sin(_preview_time * 3.2) * 0.06

		var eyes: Node3D = _preview_parts.get("eyes_pivot")
		if eyes and is_instance_valid(eyes):
			eyes.scale.y = 0.08 if _preview_blink < 0.0 else 1.0

		var wl: Node3D = _preview_parts.get("wing_left")
		var wr: Node3D = _preview_parts.get("wing_right")
		if wl and wr and is_instance_valid(wl) and is_instance_valid(wr):
			var flap := 0.14 + maxf(0.0, sin(_preview_time * 2.0)) * sin(_preview_time * 15.0) * 0.34
			wl.rotation.z = -flap
			wr.rotation.z = flap

		var tail: Node3D = _preview_parts.get("tail_pivot")
		if tail and is_instance_valid(tail):
			tail.rotation.y = sin(_preview_time * 10.0) * 0.38

		var beak: Node3D = _preview_parts.get("beak_lower")
		if beak and is_instance_valid(beak):
			var q := maxf(0.0, sin(_preview_time * 1.3) - 0.72) * 1.35
			beak.rotation.x = -q

		var wake: Node3D = _preview_parts.get("wake_root")
		if wake and is_instance_valid(wake):
			wake.visible = false


func _build_3d_preview_stage() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.25
	add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.18, 0.58, 0.96)
	sky_mat.sky_horizon_color = Color(0.76, 0.93, 1.0)
	sky_mat.ground_horizon_color = Color(0.76, 0.93, 1.0)
	sky_mat.ground_bottom_color = Color(0.10, 0.56, 0.82)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.68
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.93, 1.0)
	env.fog_density = 0.008
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Animated organic shimmering water
	var water_shader := Shader.new()
	water_shader.code = """
shader_type spatial;
render_mode specular_schlick_ggx;
varying vec3 wp;
float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wp.x * 0.22 + wp.z * 0.14 + TIME * 1.4) * 0.07 + cos(wp.z * 0.18 - wp.x * 0.10 + TIME * 1.1) * 0.06;
}
void fragment() {
	float n1 = vn(wp.xz * 0.22 + vec2(TIME * 0.22, TIME * 0.14));
	float n2 = vn(wp.xz * 0.38 - vec2(TIME * 0.16, -TIME * 0.20));
	float w = (n1 + n2) * 0.5;
	float caustic = smoothstep(0.60, 0.85, n1 * n2 * 1.8);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 col = mix(vec3(0.05, 0.36, 0.62), vec3(0.14, 0.68, 0.88), smoothstep(0.25, 0.78, w));
	col = mix(col, vec3(0.78, 0.93, 1.0), fresnel * 0.42);
	ALBEDO = mix(col, vec3(0.96, 0.99, 1.0), caustic * 0.32);
	ROUGHNESS = mix(0.20, 0.06, fresnel);
	METALLIC = 0.06;
}
"""
	var water_mat := ShaderMaterial.new()
	water_mat.shader = water_shader
	var plane := PlaneMesh.new()
	plane.size = Vector2(360, 360)
	plane.subdivide_width = 48
	plane.subdivide_depth = 48
	var wmi := MeshInstance3D.new()
	wmi.mesh = plane
	wmi.material_override = water_mat
	wmi.position = Vector3(0, -0.06, 0)
	add_child(wmi)

	# Scenic background island with lighthouse & palm trees
	var bg_island := Node3D.new()
	bg_island.position = Vector3(-16.0, 0.0, -28.0)
	add_child(bg_island)

	var sand := CylinderMesh.new()
	sand.top_radius = 8.0
	sand.bottom_radius = 11.5
	sand.height = 1.6
	Props.add_m(bg_island, sand, Props.make_mat(Color(0.95, 0.86, 0.58), 0.88), Vector3(0, 0.3, 0))
	var grass := SphereMesh.new()
	grass.radius = 6.8
	grass.height = 4.2
	Props.add_m(bg_island, grass, Props.make_mat(Color(0.24, 0.68, 0.28), 0.82), Vector3(0, 0.9, 0), Vector3.ZERO, Vector3(1.0, 0.4, 1.0))

	var lh := Props.build_lighthouse(0.45)
	lh["root"].position = Vector3(-1.8, 1.2, -1.0)
	bg_island.add_child(lh["root"])

	var palm := Props.build_palm_tree(0.85)
	palm.position = Vector3(3.2, 1.1, 1.4)
	palm.rotation_degrees = Vector3(0, 35, 0)
	bg_island.add_child(palm)

	# Cute floating lily pads around the preview duck
	for lp_pos in [Vector3(-5.8, 0.0, -3.5), Vector3(-6.9, 0.0, 1.8), Vector3(1.8, 0.0, -5.2)]:
		var lp := Props.build_lily_pad(0.65, true)
		lp.position = lp_pos
		lp.rotation.y = randf() * TAU
		add_child(lp)

	# Fluffy clouds in menu sky
	for c_pos in [Vector3(-28, 18, -55), Vector3(6, 22, -68), Vector3(-48, 25, -80)]:
		var cl := Props.build_cloud(0.75)
		cl.position = c_pos
		add_child(cl)

	_preview_holder = Node3D.new()
	_preview_holder.position = Vector3(-1.85, 0.0, 0.0)
	add_child(_preview_holder)

	var cam := Camera3D.new()
	cam.position = Vector3(-1.85, 2.45, 5.8)
	add_child(cam)
	cam.look_at(Vector3(-0.35, 0.82, 0.0), Vector3.UP)


func _rebuild_preview_model() -> void:
	for child in _preview_holder.get_children():
		child.queue_free()
	_preview_parts = VisualBuilder.build_racer_visual(GameData.get_selected_duck(), GameData.get_selected_boat())
	_preview_holder.add_child(_preview_parts["root"])


func _build_menu_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(root)

	# --- Version Label (Top-Left, small semi-transparent white) ---
	var ver_lbl := Label.new()
	ver_lbl.text = "v" + GameData.GAME_VERSION
	ver_lbl.position = Vector2(12, 6)
	ver_lbl.add_theme_font_size_override("font_size", 12)
	ver_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.62))
	root.add_child(ver_lbl)

	# --- Playful Game Logo (Top-Left, floating over water) ---
	var logo_vbox := VBoxContainer.new()
	logo_vbox.position = Vector2(32, 22)
	logo_vbox.add_theme_constant_override("separation", 0)
	root.add_child(logo_vbox)

	var title := Label.new()
	title.text = "ENTENRENNEN"
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", COL_GOLD)
	title.add_theme_color_override("font_outline_color", COL_NAVY)
	title.add_theme_constant_override("outline_size", 10)
	logo_vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Ab ins Wasser!"
	subtitle.add_theme_font_size_override("font_size", 19)
	subtitle.add_theme_color_override("font_color", Color.WHITE)
	subtitle.add_theme_color_override("font_outline_color", COL_NAVY)
	subtitle.add_theme_constant_override("outline_size", 5)
	logo_vbox.add_child(subtitle)

	# --- Minimal Controls Pill (Bottom-Left) ---
	var ctrl_pill := _make_card(Color(0.08, 0.17, 0.30, 0.78), Color(0.18, 0.32, 0.50, 0.85), 14, 14, 8)
	ctrl_pill.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ctrl_pill.offset_left = 28
	ctrl_pill.offset_right = 565
	ctrl_pill.offset_top = -66
	ctrl_pill.offset_bottom = -20
	root.add_child(ctrl_pill)

	var ctrl_lbl := Label.new()
	if TouchControlsScript.detect_touch_device():
		ctrl_lbl.text = "Links: Lenken (Auto-Gas)  •  Rechts: Turbo, Schuss & Spezial"
	else:
		ctrl_lbl.text = "WASD: Fahren  •  Space: Turbo  •  F: Schuss  •  R: Zielschuss  •  Q: Spezial"
	ctrl_lbl.add_theme_font_size_override("font_size", 13)
	ctrl_lbl.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	ctrl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ctrl_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ctrl_pill.add_child(ctrl_lbl)

	# --- Right Handcrafted Setup Card (no scrollbar!) ---
	var right_card := _make_card(COL_CARD, COL_CARD_BORDER, 20, 18, 12)
	right_card.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	right_card.offset_left = -478
	right_card.offset_right = -20
	right_card.offset_top = 14
	right_card.offset_bottom = -14
	root.add_child(right_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	right_card.add_child(vbox)

	# 1. Ente
	vbox.add_child(_make_eyebrow("ENTE"))
	var duck_sel := _make_selector(func(): _cycle_duck(-1), func(): _cycle_duck(1))
	_duck_name_lbl = duck_sel["label"]
	vbox.add_child(duck_sel["row"])

	_duck_desc_lbl = _make_body("", 13, COL_MUTED)
	vbox.add_child(_duck_desc_lbl)

	var spec_box := HBoxContainer.new()
	spec_box.add_theme_constant_override("separation", 8)
	vbox.add_child(spec_box)

	var spec_pill := _make_card(Color(1.0, 0.92, 0.65), COL_GOLD, 10, 10, 4)
	spec_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	spec_box.add_child(spec_pill)
	_duck_special_badge = _make_badge_label("", 13, COL_NAVY)
	spec_pill.add_child(_duck_special_badge)

	_duck_special_desc = _make_body("", 12, COL_MUTED)
	_duck_special_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_duck_special_desc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	spec_box.add_child(_duck_special_desc)

	vbox.add_child(_make_divider())

	# 2. Boot
	vbox.add_child(_make_eyebrow("BOOT"))
	var boat_sel := _make_selector(func(): _cycle_boat(-1), func(): _cycle_boat(1))
	_boat_name_lbl = boat_sel["label"]
	vbox.add_child(boat_sel["row"])

	_boat_desc_lbl = _make_body("", 13, COL_MUTED)
	vbox.add_child(_boat_desc_lbl)

	_speed_pips = _add_pip_row(vbox, "Tempo", Color(0.12, 0.66, 0.92))
	_accel_pips = _add_pip_row(vbox, "Antritt", Color(0.18, 0.76, 0.42))
	_handling_pips = _add_pip_row(vbox, "Kurven", Color(0.96, 0.64, 0.10))

	vbox.add_child(_make_divider())

	# 3. Strecke
	vbox.add_child(_make_eyebrow("STRECKE"))
	var track_sel := _make_selector(func(): _cycle_track(-1), func(): _cycle_track(1))
	_track_name_lbl = track_sel["label"]
	vbox.add_child(track_sel["row"])

	var tr_meta := HBoxContainer.new()
	tr_meta.add_theme_constant_override("separation", 8)
	vbox.add_child(tr_meta)

	var tag_pill := _make_card(Color(0.86, 0.95, 1.0), COL_OCEAN, 10, 10, 3)
	tag_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr_meta.add_child(tag_pill)
	_track_tag_lbl = _make_badge_label("", 12, COL_OCEAN_DARK)
	tag_pill.add_child(_track_tag_lbl)

	_track_desc_lbl = _make_body("", 12, COL_MUTED)
	_track_desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track_desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tr_meta.add_child(_track_desc_lbl)

	vbox.add_child(_make_divider())

	# 4. Tempo / Gegner-Stärke (3 direct toggle pills!)
	vbox.add_child(_make_eyebrow("GEGNER"))
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 8)
	vbox.add_child(diff_row)

	_diff_buttons.clear()
	for idx in range(GameData.ai_difficulties.size()):
		var cfg := GameData.ai_difficulties[idx]
		var btn := Button.new()
		btn.text = cfg["name"]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 30)
		btn.add_theme_font_size_override("font_size", 14)
		var captured_idx := idx
		btn.pressed.connect(func(): _select_ai_diff(captured_idx))
		diff_row.add_child(btn)
		_diff_buttons.append(btn)

	_ai_desc_lbl = _make_body("", 12, COL_MUTED)
	vbox.add_child(_ai_desc_lbl)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	# --- Action Buttons (Solo + Online Multiplayer) ---
	_bottom_action_row = HBoxContainer.new()
	_bottom_action_row.add_theme_constant_override("separation", 10)
	vbox.add_child(_bottom_action_row)

	var start_btn := Button.new()
	start_btn.text = "Los geht's!"
	start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_btn.custom_minimum_size = Vector2(0, 46)
	start_btn.add_theme_font_size_override("font_size", 20)
	start_btn.add_theme_color_override("font_color", COL_NAVY)
	start_btn.add_theme_color_override("font_hover_color", COL_NAVY)
	start_btn.add_theme_color_override("font_pressed_color", COL_NAVY)
	start_btn.add_theme_stylebox_override("normal", _make_btn_style(COL_GOLD, COL_GOLD_DARK, 14, 4))
	start_btn.add_theme_stylebox_override("hover", _make_btn_style(COL_GOLD.lightened(0.12), COL_GOLD_DARK, 14, 4))
	start_btn.add_theme_stylebox_override("pressed", _make_btn_style(COL_GOLD.darkened(0.06), COL_GOLD_DARK, 14, 2))
	start_btn.pressed.connect(_on_start_pressed)
	_bottom_action_row.add_child(start_btn)

	var online_btn := Button.new()
	online_btn.text = "Online"
	online_btn.custom_minimum_size = Vector2(138, 46)
	online_btn.add_theme_font_size_override("font_size", 19)
	online_btn.add_theme_color_override("font_color", Color.WHITE)
	online_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	online_btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	online_btn.add_theme_stylebox_override("normal", _make_btn_style(COL_OCEAN, COL_OCEAN_DARK, 14, 4))
	online_btn.add_theme_stylebox_override("hover", _make_btn_style(COL_OCEAN.lightened(0.10), COL_OCEAN_DARK, 14, 4))
	online_btn.add_theme_stylebox_override("pressed", _make_btn_style(COL_OCEAN_DARK, COL_OCEAN_DARK, 14, 2))
	online_btn.pressed.connect(_open_mp_panel)
	_bottom_action_row.add_child(online_btn)

	_build_multiplayer_panel(root)


func _build_multiplayer_panel(root: Control) -> void:
	_mp_panel = _make_card(COL_CARD, COL_CARD_BORDER, 20, 18, 14)
	_mp_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_mp_panel.offset_left = 24
	_mp_panel.offset_right = 446
	_mp_panel.offset_top = 112
	_mp_panel.offset_bottom = -78
	_mp_panel.visible = false
	root.add_child(_mp_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	_mp_panel.add_child(outer)

	var hdr := HBoxContainer.new()
	outer.add_child(hdr)

	var hdr_lbl := Label.new()
	hdr_lbl.text = "ONLINE MULTIPLAYER"
	hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_lbl.add_theme_font_size_override("font_size", 16)
	hdr_lbl.add_theme_color_override("font_color", COL_OCEAN_DARK)
	hdr.add_child(hdr_lbl)

	var close_btn := _make_arrow_btn("X", _on_mp_close_pressed)
	close_btn.custom_minimum_size = Vector2(32, 28)
	hdr.add_child(close_btn)

	outer.add_child(_make_divider())

	# --- View 1: Host or Join ---
	_mp_setup_box = VBoxContainer.new()
	_mp_setup_box.add_theme_constant_override("separation", 8)
	outer.add_child(_mp_setup_box)

	_mp_setup_box.add_child(_make_eyebrow("DEIN SPIELERNAME"))
	_mp_name_edit = _make_line_edit("Name eingeben...", 18)
	_mp_name_edit.text = NetworkManager.local_player_name if not NetworkManager.local_player_name.is_empty() else GameData.get_selected_duck().display_name
	_mp_setup_box.add_child(_mp_name_edit)

	var host_btn := Button.new()
	host_btn.text = "Neuen Raum erstellen"
	host_btn.custom_minimum_size = Vector2(0, 40)
	host_btn.add_theme_font_size_override("font_size", 16)
	host_btn.add_theme_color_override("font_color", COL_NAVY)
	host_btn.add_theme_color_override("font_hover_color", COL_NAVY)
	host_btn.add_theme_stylebox_override("normal", _make_btn_style(COL_GOLD, COL_GOLD_DARK, 12, 3))
	host_btn.add_theme_stylebox_override("hover", _make_btn_style(COL_GOLD.lightened(0.10), COL_GOLD_DARK, 12, 3))
	host_btn.pressed.connect(_on_mp_host_pressed)
	_mp_setup_box.add_child(host_btn)

	_mp_setup_box.add_child(_make_divider())
	_mp_setup_box.add_child(_make_eyebrow("ODER PER RAUMCODE BEITRETEN"))

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	_mp_setup_box.add_child(join_row)

	_mp_code_edit = _make_line_edit("z. B. K7M2P", 5)
	_mp_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_code_edit.text_submitted.connect(func(_t): _on_mp_join_pressed())
	join_row.add_child(_mp_code_edit)

	var join_btn := Button.new()
	join_btn.text = "Beitreten"
	join_btn.custom_minimum_size = Vector2(118, 36)
	join_btn.add_theme_font_size_override("font_size", 15)
	join_btn.add_theme_color_override("font_color", Color.WHITE)
	join_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	join_btn.add_theme_stylebox_override("normal", _make_btn_style(COL_OCEAN, COL_OCEAN_DARK, 10, 3))
	join_btn.add_theme_stylebox_override("hover", _make_btn_style(COL_OCEAN.lightened(0.08), COL_OCEAN_DARK, 10, 3))
	join_btn.pressed.connect(_on_mp_join_pressed)
	join_row.add_child(join_btn)

	# Collapsible optional TURN settings for strict mobile networks
	var turn_toggle := Button.new()
	turn_toggle.text = "Erweitert: Optionaler TURN-Server ▾"
	turn_toggle.flat = true
	turn_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	turn_toggle.add_theme_font_size_override("font_size", 12)
	turn_toggle.add_theme_color_override("font_color", COL_MUTED)
	turn_toggle.add_theme_color_override("font_hover_color", COL_OCEAN_DARK)
	turn_toggle.pressed.connect(func(): _mp_turn_box.visible = not _mp_turn_box.visible)
	_mp_setup_box.add_child(turn_toggle)

	_mp_turn_box = VBoxContainer.new()
	_mp_turn_box.add_theme_constant_override("separation", 4)
	_mp_turn_box.visible = false
	_mp_setup_box.add_child(_mp_turn_box)

	_mp_turn_url_edit = _make_line_edit("turn:turn.cloudflare.com:3478 (optional)", 120)
	_mp_turn_url_edit.text = NetworkManager.custom_turn_url
	_mp_turn_user_edit = _make_line_edit("TURN Benutzername (optional)", 120)
	_mp_turn_user_edit.text = NetworkManager.custom_turn_username
	_mp_turn_pass_edit = _make_line_edit("TURN Passwort / Token (optional)", 160)
	_mp_turn_pass_edit.secret = true
	_mp_turn_pass_edit.text = NetworkManager.custom_turn_credential
	_mp_turn_box.add_child(_mp_turn_url_edit)
	_mp_turn_box.add_child(_mp_turn_user_edit)
	_mp_turn_box.add_child(_mp_turn_pass_edit)

	# --- View 2: Active Lobby ---
	_mp_lobby_box = VBoxContainer.new()
	_mp_lobby_box.add_theme_constant_override("separation", 8)
	_mp_lobby_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mp_lobby_box.visible = false
	outer.add_child(_mp_lobby_box)

	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 8)
	_mp_lobby_box.add_child(code_row)

	var code_card := _make_card(Color(0.88, 0.96, 1.0), COL_OCEAN, 12, 12, 6)
	code_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_row.add_child(code_card)

	_mp_room_code_lbl = Label.new()
	_mp_room_code_lbl.text = "Code: -----"
	_mp_room_code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mp_room_code_lbl.add_theme_font_size_override("font_size", 22)
	_mp_room_code_lbl.add_theme_color_override("font_color", COL_NAVY)
	code_card.add_child(_mp_room_code_lbl)

	_mp_copy_btn = Button.new()
	_mp_copy_btn.text = "Kopieren"
	_mp_copy_btn.custom_minimum_size = Vector2(96, 38)
	_mp_copy_btn.add_theme_font_size_override("font_size", 14)
	_mp_copy_btn.add_theme_color_override("font_color", Color.WHITE)
	_mp_copy_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_mp_copy_btn.add_theme_stylebox_override("normal", _make_btn_style(COL_OCEAN, COL_OCEAN_DARK, 10, 3))
	_mp_copy_btn.add_theme_stylebox_override("hover", _make_btn_style(COL_OCEAN.lightened(0.08), COL_OCEAN_DARK, 10, 3))
	_mp_copy_btn.pressed.connect(_on_mp_copy_code)
	code_row.add_child(_mp_copy_btn)

	_mp_lobby_box.add_child(_make_eyebrow("SPIELER IN DER LOBBY"))

	var list_scroll := ScrollContainer.new()
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.custom_minimum_size = Vector2(0, 120)
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_mp_lobby_box.add_child(list_scroll)

	_mp_players_lbl = _make_body("", 14, COL_NAVY)
	_mp_players_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.add_child(_mp_players_lbl)

	var ai_row := HBoxContainer.new()
	ai_row.add_theme_constant_override("separation", 8)
	_mp_lobby_box.add_child(ai_row)

	_mp_ai_minus_btn = _make_arrow_btn("-", func(): _change_mp_ai_count(-1))
	ai_row.add_child(_mp_ai_minus_btn)

	_mp_ai_count_lbl = Label.new()
	_mp_ai_count_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_ai_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mp_ai_count_lbl.add_theme_font_size_override("font_size", 14)
	_mp_ai_count_lbl.add_theme_color_override("font_color", COL_NAVY)
	ai_row.add_child(_mp_ai_count_lbl)

	_mp_ai_plus_btn = _make_arrow_btn("+", func(): _change_mp_ai_count(1))
	ai_row.add_child(_mp_ai_plus_btn)

	_mp_wait_lbl = _make_body("Klicke auf 'Bereit', sobald du deine Ente & dein Boot gewählt hast!", 12, COL_MUTED)
	_mp_lobby_box.add_child(_mp_wait_lbl)

	_mp_ready_btn = Button.new()
	_mp_ready_btn.text = "Bereit!"
	_mp_ready_btn.custom_minimum_size = Vector2(0, 42)
	_mp_ready_btn.add_theme_font_size_override("font_size", 17)
	_mp_ready_btn.add_theme_color_override("font_color", COL_NAVY)
	_mp_ready_btn.add_theme_color_override("font_hover_color", COL_NAVY)
	_mp_ready_btn.add_theme_stylebox_override("normal", _make_btn_style(COL_GOLD, COL_GOLD_DARK, 12, 4))
	_mp_ready_btn.add_theme_stylebox_override("hover", _make_btn_style(COL_GOLD.lightened(0.10), COL_GOLD_DARK, 12, 4))
	_mp_ready_btn.pressed.connect(_on_mp_ready_pressed)
	_mp_lobby_box.add_child(_mp_ready_btn)

	_mp_start_race_btn = Button.new()
	_mp_start_race_btn.text = "Online-Rennen starten!"
	_mp_start_race_btn.custom_minimum_size = Vector2(0, 42)
	_mp_start_race_btn.add_theme_font_size_override("font_size", 17)
	_mp_start_race_btn.add_theme_color_override("font_color", COL_NAVY)
	_mp_start_race_btn.add_theme_color_override("font_hover_color", COL_NAVY)
	_mp_start_race_btn.add_theme_color_override("font_disabled_color", Color(0.45, 0.50, 0.56))
	_mp_start_race_btn.add_theme_stylebox_override("normal", _make_btn_style(COL_GOLD, COL_GOLD_DARK, 12, 4))
	_mp_start_race_btn.add_theme_stylebox_override("hover", _make_btn_style(COL_GOLD.lightened(0.10), COL_GOLD_DARK, 12, 4))
	_mp_start_race_btn.add_theme_stylebox_override("disabled", _make_btn_style(Color(0.86, 0.85, 0.81), COL_CARD_BORDER, 12, 2))
	_mp_start_race_btn.pressed.connect(_on_mp_start_race_pressed)
	_mp_lobby_box.add_child(_mp_start_race_btn)

	var leave_btn := Button.new()
	leave_btn.text = "Raum verlassen"
	leave_btn.custom_minimum_size = Vector2(0, 32)
	leave_btn.add_theme_font_size_override("font_size", 13)
	leave_btn.add_theme_color_override("font_color", Color(0.76, 0.18, 0.16))
	leave_btn.add_theme_stylebox_override("normal", _make_btn_style(Color(0.96, 0.90, 0.89), Color(0.86, 0.72, 0.70), 10, 2))
	leave_btn.add_theme_stylebox_override("hover", _make_btn_style(Color(0.98, 0.93, 0.92), Color(0.86, 0.72, 0.70), 10, 2))
	leave_btn.pressed.connect(_on_mp_leave_pressed)
	_mp_lobby_box.add_child(leave_btn)

	# --- Status footer ---
	_mp_status_lbl = _make_body("Serverloses WebRTC (Web & Smartphone).", 12, COL_MUTED)
	outer.add_child(_mp_status_lbl)


func _make_line_edit(placeholder: String, max_len: int) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.max_length = max_len
	le.custom_minimum_size = Vector2(0, 34)
	le.add_theme_font_size_override("font_size", 15)
	le.add_theme_color_override("font_color", COL_NAVY)
	le.add_theme_color_override("font_placeholder_color", Color(0.52, 0.58, 0.66))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.border_color = COL_CARD_BORDER
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	le.add_theme_stylebox_override("normal", sb)
	le.add_theme_stylebox_override("focus", sb)
	return le


func _connect_network_signals() -> void:
	NetworkManager.room_created.connect(_on_net_room_created)
	NetworkManager.connection_status_changed.connect(_on_net_status_changed)
	NetworkManager.lobby_updated.connect(_on_net_lobby_updated)
	NetworkManager.race_starting.connect(_on_net_race_starting)
	NetworkManager.connection_failed.connect(_on_net_connection_failed)
	NetworkManager.host_disconnected.connect(_on_net_host_disconnected)


func _open_mp_panel() -> void:
	_mp_panel.visible = true
	_refresh_mp_ui()


func _on_mp_close_pressed() -> void:
	if NetworkManager.is_multiplayer:
		NetworkManager.leave_room()
	_mp_panel.visible = false
	_refresh_all()


func _apply_turn_inputs() -> void:
	NetworkManager.custom_turn_url = _mp_turn_url_edit.text.strip_edges()
	NetworkManager.custom_turn_username = _mp_turn_user_edit.text.strip_edges()
	NetworkManager.custom_turn_credential = _mp_turn_pass_edit.text.strip_edges()


func _on_mp_host_pressed() -> void:
	_apply_turn_inputs()
	_mp_status_lbl.add_theme_color_override("font_color", COL_MUTED)
	if NetworkManager.host_room(_mp_name_edit.text):
		_refresh_mp_ui()


func _on_mp_join_pressed() -> void:
	_apply_turn_inputs()
	_mp_status_lbl.add_theme_color_override("font_color", COL_MUTED)
	if NetworkManager.join_room(_mp_code_edit.text, _mp_name_edit.text):
		_refresh_mp_ui()


func _on_mp_copy_code() -> void:
	if not NetworkManager.room_code.is_empty():
		DisplayServer.clipboard_set(NetworkManager.room_code)
		_mp_copy_btn.text = "Kopiert!"
		await get_tree().create_timer(1.5).timeout
		if is_instance_valid(_mp_copy_btn):
			_mp_copy_btn.text = "Kopieren"


func _change_mp_ai_count(delta_val: int) -> void:
	if not NetworkManager.is_host():
		return
	NetworkManager.set_ai_count(NetworkManager.get_effective_ai_count() + delta_val)
	_refresh_mp_ui()


func _on_mp_ready_pressed() -> void:
	NetworkManager.toggle_local_ready()
	_refresh_mp_ui()


func _on_mp_start_race_pressed() -> void:
	NetworkManager.start_multiplayer_race()


func _on_mp_leave_pressed() -> void:
	NetworkManager.leave_room()
	_mp_status_lbl.text = "Raum verlassen."
	_mp_status_lbl.add_theme_color_override("font_color", COL_MUTED)
	_refresh_mp_ui()


func _on_net_room_created(_code: String) -> void:
	_refresh_mp_ui()


func _on_net_status_changed(txt: String) -> void:
	if _mp_status_lbl:
		_mp_status_lbl.text = txt
		_mp_status_lbl.add_theme_color_override("font_color", COL_OCEAN_DARK)


func _on_net_lobby_updated() -> void:
	_refresh_all()
	_refresh_mp_ui()


func _on_net_race_starting(_cfg: Dictionary) -> void:
	get_tree().change_scene_to_file("res://scenes/race.tscn")


func _on_net_connection_failed(reason: String) -> void:
	if _mp_status_lbl:
		_mp_status_lbl.text = reason
		_mp_status_lbl.add_theme_color_override("font_color", Color(0.82, 0.18, 0.16))
	_refresh_mp_ui()


func _on_net_host_disconnected() -> void:
	if _mp_status_lbl:
		_mp_status_lbl.text = "Der Host hat den Raum geschlossen."
		_mp_status_lbl.add_theme_color_override("font_color", Color(0.82, 0.18, 0.16))
	_refresh_mp_ui()


func _refresh_mp_ui() -> void:
	if _mp_panel == null:
		return
	var in_room := NetworkManager.is_multiplayer
	_mp_setup_box.visible = not in_room
	_mp_lobby_box.visible = in_room
	if _bottom_action_row:
		_bottom_action_row.visible = not in_room
	if not in_room:
		return

	_mp_room_code_lbl.text = "Code: %s" % NetworkManager.room_code
	var am_host := NetworkManager.is_host()
	var eff_ai := NetworkManager.get_effective_ai_count()
	var max_ai := NetworkManager.get_max_ai_count()
	var total_ducks := NetworkManager.players.size() + eff_ai
	_mp_ai_count_lbl.text = "KI-Gegner: %d  (Gesamt: %d / %d)" % [eff_ai, total_ducks, NetworkManager.MAX_PLAYERS]
	_mp_ai_minus_btn.visible = am_host
	_mp_ai_plus_btn.visible = am_host
	_mp_ai_minus_btn.disabled = (eff_ai <= 0)
	_mp_ai_plus_btn.disabled = (eff_ai >= max_ai)

	_mp_start_race_btn.visible = am_host
	_mp_ready_btn.visible = not am_host
	_mp_wait_lbl.visible = not am_host

	if am_host:
		var counts := NetworkManager.get_ready_counts()
		var can_start := NetworkManager.can_host_start_race()
		_mp_start_race_btn.disabled = not can_start
		if can_start:
			_mp_start_race_btn.text = "Online-Rennen starten!"
		else:
			_mp_start_race_btn.text = "Warte auf Bereit (%d/%d)..." % [counts["ready"], counts["total"]]
	else:
		if NetworkManager.local_ready:
			_mp_ready_btn.text = "✓ Bereit! (klicken zum Abbrechen)"
			_mp_ready_btn.add_theme_color_override("font_color", Color.WHITE)
			_mp_ready_btn.add_theme_color_override("font_hover_color", Color.WHITE)
			_mp_ready_btn.add_theme_stylebox_override("normal", _make_btn_style(Color(0.16, 0.72, 0.36), Color(0.10, 0.50, 0.24), 12, 4))
			_mp_ready_btn.add_theme_stylebox_override("hover", _make_btn_style(Color(0.20, 0.78, 0.42), Color(0.10, 0.50, 0.24), 12, 4))
			_mp_wait_lbl.text = "Du bist bereit! Warte darauf, dass der Host startet..."
		else:
			_mp_ready_btn.text = "Bereit!"
			_mp_ready_btn.add_theme_color_override("font_color", COL_NAVY)
			_mp_ready_btn.add_theme_color_override("font_hover_color", COL_NAVY)
			_mp_ready_btn.add_theme_stylebox_override("normal", _make_btn_style(COL_GOLD, COL_GOLD_DARK, 12, 4))
			_mp_ready_btn.add_theme_stylebox_override("hover", _make_btn_style(COL_GOLD.lightened(0.10), COL_GOLD_DARK, 12, 4))
			_mp_wait_lbl.text = "Wähle rechts deine Ente & dein Boot und klicke dann auf 'Bereit!'."

	var my_id := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 1
	var peer_ids: Array = NetworkManager.players.keys()
	peer_ids.sort()
	var lines: Array[String] = []
	for pid in peer_ids:
		var info: Dictionary = NetworkManager.players[pid]
		var d_idx := clampi(int(info.get("duck_index", 0)), 0, GameData.ducks.size() - 1)
		var b_idx := clampi(int(info.get("boat_index", 0)), 0, GameData.boats.size() - 1)
		var is_p_host := (int(pid) == 1)
		var is_p_ready := true if is_p_host else bool(info.get("ready", false))
		var role_tag := " [Host]" if is_p_host else (" [✓ Bereit]" if is_p_ready else " [wartet...]")
		if int(pid) == my_id:
			role_tag += " (Du)"
		lines.append("• %s%s\n   %s · %s" % [
			String(info.get("name", "Spieler")),
			role_tag,
			GameData.ducks[d_idx].display_name,
			GameData.boats[b_idx].display_name,
		])
	if lines.is_empty():
		_mp_players_lbl.text = "Verbinde mit Lobby..."
	else:
		_mp_players_lbl.text = "\n".join(lines)


func _cycle_duck(dir: int) -> void:
	var n := GameData.ducks.size()
	GameData.selected_duck_index = (GameData.selected_duck_index + dir + n) % n
	_refresh_all()
	if NetworkManager.is_multiplayer:
		NetworkManager.update_local_selection()


func _cycle_boat(dir: int) -> void:
	var n := GameData.boats.size()
	GameData.selected_boat_index = (GameData.selected_boat_index + dir + n) % n
	_refresh_all()
	if NetworkManager.is_multiplayer:
		NetworkManager.update_local_selection()


func _cycle_track(dir: int) -> void:
	if NetworkManager.is_multiplayer and not NetworkManager.is_host():
		return
	var n := GameData.tracks.size()
	GameData.selected_track_index = (GameData.selected_track_index + dir + n) % n
	_refresh_all()
	if NetworkManager.is_multiplayer:
		NetworkManager.update_host_lobby_settings()


func _select_ai_diff(idx: int) -> void:
	if NetworkManager.is_multiplayer and not NetworkManager.is_host():
		return
	GameData.selected_ai_difficulty = idx
	_refresh_all()
	if NetworkManager.is_multiplayer:
		NetworkManager.update_host_lobby_settings()


func _refresh_all() -> void:
	var duck = GameData.get_selected_duck()
	var boat = GameData.get_selected_boat()
	var track = GameData.get_selected_track()
	var ai_cfg := GameData.get_selected_ai_config()

	_duck_name_lbl.text = duck.display_name
	_duck_desc_lbl.text = duck.description
	_duck_special_badge.text = duck.special_name
	_duck_special_desc.text = duck.special_description

	_boat_name_lbl.text = boat.display_name
	_boat_desc_lbl.text = boat.description
	_set_pips(_speed_pips, boat.speed_rating, Color(0.12, 0.66, 0.92))
	_set_pips(_accel_pips, boat.accel_rating, Color(0.18, 0.76, 0.42))
	_set_pips(_handling_pips, boat.handling_rating, Color(0.96, 0.64, 0.10))

	_track_name_lbl.text = track.display_name
	_track_tag_lbl.text = track.difficulty
	_track_desc_lbl.text = track.description

	for i in range(_diff_buttons.size()):
		var active := (i == GameData.selected_ai_difficulty)
		var btn := _diff_buttons[i]
		if active:
			btn.add_theme_color_override("font_color", Color.WHITE)
			btn.add_theme_color_override("font_hover_color", Color.WHITE)
			btn.add_theme_stylebox_override("normal", _make_btn_style(COL_OCEAN, COL_OCEAN_DARK, 10, 3))
			btn.add_theme_stylebox_override("hover", _make_btn_style(COL_OCEAN.lightened(0.08), COL_OCEAN_DARK, 10, 3))
		else:
			btn.add_theme_color_override("font_color", COL_NAVY)
			btn.add_theme_color_override("font_hover_color", COL_NAVY)
			btn.add_theme_stylebox_override("normal", _make_btn_style(Color(0.91, 0.89, 0.84), COL_CARD_BORDER, 10, 2))
			btn.add_theme_stylebox_override("hover", _make_btn_style(Color(0.95, 0.93, 0.88), COL_CARD_BORDER, 10, 2))

	_ai_desc_lbl.text = ai_cfg["description"]
	_rebuild_preview_model()


func _on_start_pressed() -> void:
	if NetworkManager.is_multiplayer:
		NetworkManager.leave_room()
	get_tree().change_scene_to_file("res://scenes/race.tscn")


func _make_selector(on_prev: Callable, on_next: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var prev_btn := _make_arrow_btn("<", on_prev)
	row.add_child(prev_btn)

	var lbl := Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 19)
	lbl.add_theme_color_override("font_color", COL_NAVY)
	row.add_child(lbl)

	var next_btn := _make_arrow_btn(">", on_next)
	row.add_child(next_btn)

	return {"row": row, "label": lbl}


func _make_arrow_btn(glyph: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = glyph
	b.custom_minimum_size = Vector2(36, 30)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", COL_NAVY)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _make_btn_style(Color(0.91, 0.89, 0.84), COL_CARD_BORDER, 10, 2))
	b.add_theme_stylebox_override("hover", _make_btn_style(COL_OCEAN, COL_OCEAN_DARK, 10, 2))
	b.add_theme_stylebox_override("pressed", _make_btn_style(COL_OCEAN_DARK, COL_OCEAN_DARK, 10, 1))
	b.pressed.connect(cb)
	return b


func _add_pip_row(parent: VBoxContainer, stat_name: String, color: Color) -> Array[Panel]:
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	parent.add_child(hbox)

	var lbl := _make_body(stat_name, 13, COL_NAVY)
	lbl.custom_minimum_size = Vector2(72, 0)
	hbox.add_child(lbl)

	var pips: Array[Panel] = []
	for i in range(5):
		var p := Panel.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.custom_minimum_size = Vector2(0, 10)
		hbox.add_child(p)
		pips.append(p)
	_set_pips(pips, 3, color)
	return pips


func _set_pips(pips: Array[Panel], count: int, active_color: Color) -> void:
	for i in range(pips.size()):
		var sb := StyleBoxFlat.new()
		sb.bg_color = active_color if i < count else Color(0.86, 0.84, 0.78)
		sb.corner_radius_top_left = 5
		sb.corner_radius_top_right = 5
		sb.corner_radius_bottom_left = 5
		sb.corner_radius_bottom_right = 5
		pips[i].add_theme_stylebox_override("panel", sb)


func _make_eyebrow(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", COL_OCEAN)
	return l


func _make_badge_label(txt: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


func _make_body(txt: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _make_divider() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0.88, 0.85, 0.78)
	r.custom_minimum_size = Vector2(0, 1)
	return r


func _make_card(bg: Color, border: Color, radius: int, pad_x: int, pad_y: int) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 4
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_btn_style(bg: Color, border: Color, radius: int, bottom_w: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_bottom = bottom_w
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	return sb
