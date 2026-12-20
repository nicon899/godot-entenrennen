extends Node3D

const VisualBuilder = preload("res://scripts/visuals/racer_visual_builder.gd")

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


func _ready() -> void:
	_build_3d_preview_stage()
	_build_menu_ui()
	_refresh_all()


func _unhandled_input(event: InputEvent) -> void:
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

	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.12, 0.64, 0.86)
	water_mat.roughness = 0.18
	var plane := PlaneMesh.new()
	plane.size = Vector2(360, 360)
	var wmi := MeshInstance3D.new()
	wmi.mesh = plane
	wmi.material_override = water_mat
	wmi.position = Vector3(0, -0.05, 0)
	add_child(wmi)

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
	ctrl_pill.offset_right = 465
	ctrl_pill.offset_top = -66
	ctrl_pill.offset_bottom = -20
	root.add_child(ctrl_pill)

	var ctrl_lbl := Label.new()
	ctrl_lbl.text = "WASD: Fahren   •   Leertaste: Nitro   •   F: Schuss   •   Q: Spezial"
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

	# --- Big Glossy Play Button (pinned at bottom) ---
	var start_btn := Button.new()
	start_btn.text = "Los geht's!"
	start_btn.custom_minimum_size = Vector2(0, 46)
	start_btn.add_theme_font_size_override("font_size", 22)
	start_btn.add_theme_color_override("font_color", COL_NAVY)
	start_btn.add_theme_color_override("font_hover_color", COL_NAVY)
	start_btn.add_theme_color_override("font_pressed_color", COL_NAVY)
	start_btn.add_theme_stylebox_override("normal", _make_btn_style(COL_GOLD, COL_GOLD_DARK, 14, 4))
	start_btn.add_theme_stylebox_override("hover", _make_btn_style(COL_GOLD.lightened(0.12), COL_GOLD_DARK, 14, 4))
	start_btn.add_theme_stylebox_override("pressed", _make_btn_style(COL_GOLD.darkened(0.06), COL_GOLD_DARK, 14, 2))
	start_btn.pressed.connect(_on_start_pressed)
	vbox.add_child(start_btn)


func _cycle_duck(dir: int) -> void:
	var n := GameData.ducks.size()
	GameData.selected_duck_index = (GameData.selected_duck_index + dir + n) % n
	_refresh_all()


func _cycle_boat(dir: int) -> void:
	var n := GameData.boats.size()
	GameData.selected_boat_index = (GameData.selected_boat_index + dir + n) % n
	_refresh_all()


func _cycle_track(dir: int) -> void:
	var n := GameData.tracks.size()
	GameData.selected_track_index = (GameData.selected_track_index + dir + n) % n
	_refresh_all()


func _select_ai_diff(idx: int) -> void:
	GameData.selected_ai_difficulty = idx
	_refresh_all()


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
	get_tree().change_scene_to_file("res://scenes/race.tscn")


func _make_selector(on_prev: Callable, on_next: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var prev_btn := _make_arrow_btn("◀", on_prev)
	row.add_child(prev_btn)

	var lbl := Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 19)
	lbl.add_theme_color_override("font_color", COL_NAVY)
	row.add_child(lbl)

	var next_btn := _make_arrow_btn("▶", on_next)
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
