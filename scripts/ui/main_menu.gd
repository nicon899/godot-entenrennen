extends Node3D

const VisualBuilder = preload("res://scripts/visuals/racer_visual_builder.gd")

var _preview_holder: Node3D
var _preview_time: float = 0.0

# UI Labels to update when selection changes
var _duck_name_lbl: Label
var _duck_desc_lbl: Label
var _duck_special_lbl: Label

var _boat_name_lbl: Label
var _boat_desc_lbl: Label
var _speed_bar: ProgressBar
var _accel_bar: ProgressBar
var _handling_bar: ProgressBar

var _track_name_lbl: Label
var _track_diff_lbl: Label
var _track_desc_lbl: Label


func _ready() -> void:
	_build_3d_preview_stage()
	_build_menu_ui()
	_refresh_all()


func _process(delta: float) -> void:
	_preview_time += delta
	if _preview_holder:
		_preview_holder.rotate_y(delta * 0.65)
		_preview_holder.position.y = sin(_preview_time * 3.0) * 0.1


func _build_3d_preview_stage() -> void:
	# Lighting & bright sky
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.2
	add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.18, 0.56, 0.94)
	sky_mat.sky_horizon_color = Color(0.76, 0.92, 1.0)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Water plane
	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.12, 0.60, 0.84)
	water_mat.roughness = 0.2
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 120)
	var wmi := MeshInstance3D.new()
	wmi.mesh = plane
	wmi.material_override = water_mat
	wmi.position = Vector3(0, -0.05, 0)
	add_child(wmi)

	# Preview holder shifted slightly left so UI fits cleanly on the right
	_preview_holder = Node3D.new()
	_preview_holder.position = Vector3(-1.8, 0.0, 0.0)
	add_child(_preview_holder)

	var cam := Camera3D.new()
	cam.position = Vector3(-1.8, 2.6, 6.2)
	add_child(cam)
	cam.look_at(Vector3(-0.3, 0.8, 0.0), Vector3.UP)


func _rebuild_preview_model() -> void:
	for child in _preview_holder.get_children():
		child.queue_free()
	var parts := VisualBuilder.build_racer_visual(GameData.get_selected_duck(), GameData.get_selected_boat())
	_preview_holder.add_child(parts["root"])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		_on_start_pressed()


func _build_menu_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(root)

	# Title top-left
	var title_box := _make_panel(Color(0.05, 0.14, 0.26, 0.82))
	title_box.position = Vector2(28, 24)
	root.add_child(title_box)

	var t_vbox := VBoxContainer.new()
	title_box.add_child(t_vbox)
	t_vbox.add_child(_make_label("ENTENRENNEN", 42, Color(1.0, 0.88, 0.18)))
	t_vbox.add_child(_make_label("3D-Bootsrennen auf dem Wasser - 3 Runden", 16, Color(0.82, 0.94, 1.0)))

	# Controls cheat-sheet bottom-left
	var ctrl_box := _make_panel(Color(0.05, 0.14, 0.26, 0.80))
	ctrl_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ctrl_box.offset_left = 28
	ctrl_box.offset_right = 430
	ctrl_box.offset_top = -168
	ctrl_box.offset_bottom = -24
	root.add_child(ctrl_box)

	var c_vbox := VBoxContainer.new()
	ctrl_box.add_child(c_vbox)
	c_vbox.add_child(_make_label("STEUERUNG", 18, Color(1.0, 0.88, 0.2)))
	c_vbox.add_child(_make_label("W / S oder Pfeile: Gas / Bremse", 14, Color.WHITE))
	c_vbox.add_child(_make_label("A / D oder Pfeile: Lenken", 14, Color.WHITE))
	c_vbox.add_child(_make_label("Leertaste: Nitro-Schub (25% Energie)", 14, Color(0.45, 0.94, 1.0)))
	c_vbox.add_child(_make_label("F oder E: Gegner abschiessen (30% Energie)", 14, Color(1.0, 0.55, 0.85)))
	c_vbox.add_child(_make_label("Q oder Shift: Spezialkraft (100% Energie)", 14, Color(1.0, 0.88, 0.2)))

	# Selection Panel on the right side
	var right_panel := _make_panel(Color(0.05, 0.13, 0.24, 0.90))
	right_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	right_panel.offset_left = -480
	right_panel.offset_right = -24
	right_panel.offset_top = 18
	right_panel.offset_bottom = -18
	root.add_child(right_panel)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 10)
	right_panel.add_child(outer_vbox)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer_vbox.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(vbox)

	# --- 1. Ente ---
	vbox.add_child(_make_section_header("1. ENTE WAEHLEN"))
	var duck_row := _make_selector_row(
		func(): _cycle_duck(-1),
		func(): _cycle_duck(1)
	)
	_duck_name_lbl = duck_row["label"]
	vbox.add_child(duck_row["container"])

	_duck_desc_lbl = _make_label("", 13, Color(0.85, 0.92, 0.98))
	_duck_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_duck_desc_lbl)

	_duck_special_lbl = _make_label("", 13, Color(1.0, 0.86, 0.22))
	_duck_special_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_duck_special_lbl)

	vbox.add_child(HSeparator.new())

	# --- 2. Boot ---
	vbox.add_child(_make_section_header("2. BOOT WAEHLEN"))
	var boat_row := _make_selector_row(
		func(): _cycle_boat(-1),
		func(): _cycle_boat(1)
	)
	_boat_name_lbl = boat_row["label"]
	vbox.add_child(boat_row["container"])

	_boat_desc_lbl = _make_label("", 13, Color(0.85, 0.92, 0.98))
	_boat_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_boat_desc_lbl)

	_speed_bar = _add_stat_row(vbox, "Geschwindigkeit", Color(0.25, 0.85, 1.0))
	_accel_bar = _add_stat_row(vbox, "Beschleunigung", Color(0.35, 0.95, 0.45))
	_handling_bar = _add_stat_row(vbox, "Handling", Color(1.0, 0.78, 0.2))

	vbox.add_child(HSeparator.new())

	# --- 3. Strecke ---
	vbox.add_child(_make_section_header("3. STRECKE WAEHLEN"))
	var track_row := _make_selector_row(
		func(): _cycle_track(-1),
		func(): _cycle_track(1)
	)
	_track_name_lbl = track_row["label"]
	vbox.add_child(track_row["container"])

	_track_diff_lbl = _make_label("", 14, Color(1.0, 0.86, 0.25))
	vbox.add_child(_track_diff_lbl)

	_track_desc_lbl = _make_label("", 13, Color(0.85, 0.92, 0.98))
	_track_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_track_desc_lbl)

	# Start Race Button (always pinned at the bottom, outside scroll)
	var start_btn := Button.new()
	start_btn.text = "RENNEN STARTEN! (Enter)"
	start_btn.custom_minimum_size = Vector2(0, 52)
	start_btn.add_theme_font_size_override("font_size", 22)
	var btn_style := StyleBoxFlat.new()
	btn_style.bg_color = Color(0.16, 0.72, 0.34)
	btn_style.corner_radius_top_left = 10
	btn_style.corner_radius_top_right = 10
	btn_style.corner_radius_bottom_left = 10
	btn_style.corner_radius_bottom_right = 10
	start_btn.add_theme_stylebox_override("normal", btn_style)
	start_btn.pressed.connect(_on_start_pressed)
	outer_vbox.add_child(start_btn)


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


func _refresh_all() -> void:
	var duck = GameData.get_selected_duck()
	var boat = GameData.get_selected_boat()
	var track = GameData.get_selected_track()

	_duck_name_lbl.text = duck.display_name
	_duck_desc_lbl.text = duck.description
	_duck_special_lbl.text = "Spezialkraft (100%% Energie): %s - %s" % [duck.special_name, duck.special_description]

	_boat_name_lbl.text = boat.display_name
	_boat_desc_lbl.text = boat.description
	_speed_bar.value = boat.speed_rating
	_accel_bar.value = boat.accel_rating
	_handling_bar.value = boat.handling_rating

	_track_name_lbl.text = track.display_name
	_track_diff_lbl.text = "Schwierigkeit: %s" % track.difficulty
	_track_desc_lbl.text = track.description

	_rebuild_preview_model()


func _on_start_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/race.tscn")


func _make_selector_row(on_prev: Callable, on_next: Callable) -> Dictionary:
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)

	var prev_btn := Button.new()
	prev_btn.text = "<"
	prev_btn.custom_minimum_size = Vector2(44, 38)
	prev_btn.pressed.connect(on_prev)
	hbox.add_child(prev_btn)

	var lbl := _make_label("", 22, Color.WHITE)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hbox.add_child(lbl)

	var next_btn := Button.new()
	next_btn.text = ">"
	next_btn.custom_minimum_size = Vector2(44, 38)
	next_btn.pressed.connect(on_next)
	hbox.add_child(next_btn)

	return {"container": hbox, "label": lbl}


func _add_stat_row(parent: VBoxContainer, stat_name: String, color: Color) -> ProgressBar:
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	parent.add_child(hbox)

	var lbl := _make_label(stat_name, 14, Color(0.9, 0.95, 1.0))
	lbl.custom_minimum_size = Vector2(130, 0)
	hbox.add_child(lbl)

	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = 5
	bar.step = 1
	bar.show_percentage = false
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size = Vector2(0, 16)

	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.corner_radius_top_left = 4
	fill.corner_radius_top_right = 4
	fill.corner_radius_bottom_left = 4
	fill.corner_radius_bottom_right = 4
	bar.add_theme_stylebox_override("fill", fill)

	hbox.add_child(bar)
	return bar


func _make_section_header(txt: String) -> Label:
	return _make_label(txt, 16, Color(0.55, 0.88, 1.0))


func _make_panel(bg: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = 14
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14
	sb.corner_radius_bottom_right = 14
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_label(txt: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l
