extends CanvasLayer

signal restart_requested
signal menu_requested
signal resume_requested

var _track_label: Label
var _lap_label: Label
var _time_label: Label
var _place_label: Label
var _speed_label: Label
var _energy_bar: ProgressBar
var _energy_text: Label
var _ability_status_label: Label
var _nitro_hint: Label
var _shoot_hint: Label
var _special_hint: Label

var _countdown_label: Label
var _event_label: Label
var _event_timer: float = 0.0

var _pause_panel: PanelContainer
var _finish_panel: PanelContainer
var _finish_title: Label
var _finish_list: Label

var _energy_fill_style: StyleBoxFlat


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _process(delta: float) -> void:
	if _pause_panel and _pause_panel.visible and Input.is_action_just_pressed("pause_race"):
		emit_signal("resume_requested")
		return
	if _event_timer > 0.0:
		_event_timer -= delta
		if _event_timer <= 0.0:
			_event_label.visible = false
		elif _event_timer < 0.5:
			_event_label.modulate.a = _event_timer / 0.5


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- Top-Left Info Box ---
	var top_left := _make_panel(Color(0.06, 0.14, 0.24, 0.78))
	top_left.position = Vector2(20, 18)
	root.add_child(top_left)

	var tl_vbox := VBoxContainer.new()
	top_left.add_child(tl_vbox)

	_track_label = _make_label("Ententeich-Rundkurs", 18, Color(0.7, 0.92, 1.0))
	_lap_label = _make_label("Runde 1 / 3", 28, Color.WHITE)
	_time_label = _make_label("Zeit: 00:00.0", 20, Color(0.95, 0.95, 0.85))
	tl_vbox.add_child(_track_label)
	tl_vbox.add_child(_lap_label)
	tl_vbox.add_child(_time_label)

	# --- Top-Right Placement & Speed ---
	var top_right := _make_panel(Color(0.06, 0.14, 0.24, 0.78))
	top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right.offset_left = -220
	top_right.offset_top = 18
	top_right.offset_right = -20
	top_right.offset_bottom = 118
	root.add_child(top_right)

	var tr_vbox := VBoxContainer.new()
	top_right.add_child(tr_vbox)

	_place_label = _make_label("1. / 4", 36, Color(1.0, 0.86, 0.18))
	_place_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label = _make_label("0 km/h", 20, Color(0.85, 0.96, 1.0))
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr_vbox.add_child(_place_label)
	tr_vbox.add_child(_speed_label)

	# --- Bottom-Center Energy Bar & Ability Hints ---
	var bottom_panel := _make_panel(Color(0.06, 0.14, 0.24, 0.84))
	bottom_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom_panel.offset_left = -290
	bottom_panel.offset_right = 290
	bottom_panel.offset_top = -132
	bottom_panel.offset_bottom = -16
	root.add_child(bottom_panel)

	var bot_vbox := VBoxContainer.new()
	bot_vbox.add_theme_constant_override("separation", 6)
	bottom_panel.add_child(bot_vbox)

	var bar_header := HBoxContainer.new()
	bot_vbox.add_child(bar_header)

	_energy_text = _make_label("ENERGIE: 0%", 18, Color(0.75, 0.95, 1.0))
	_energy_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_header.add_child(_energy_text)

	_ability_status_label = _make_label("", 18, Color(1.0, 0.88, 0.2))
	_ability_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bar_header.add_child(_ability_status_label)

	_energy_bar = ProgressBar.new()
	_energy_bar.min_value = 0.0
	_energy_bar.max_value = GameData.MAX_ENERGY
	_energy_bar.value = 0.0
	_energy_bar.show_percentage = false
	_energy_bar.custom_minimum_size = Vector2(0, 26)

	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = Color(0.12, 0.18, 0.28)
	bg_style.corner_radius_top_left = 8
	bg_style.corner_radius_top_right = 8
	bg_style.corner_radius_bottom_left = 8
	bg_style.corner_radius_bottom_right = 8
	_energy_bar.add_theme_stylebox_override("background", bg_style)

	_energy_fill_style = StyleBoxFlat.new()
	_energy_fill_style.bg_color = Color(0.22, 0.78, 1.0)
	_energy_fill_style.corner_radius_top_left = 8
	_energy_fill_style.corner_radius_top_right = 8
	_energy_fill_style.corner_radius_bottom_left = 8
	_energy_fill_style.corner_radius_bottom_right = 8
	_energy_bar.add_theme_stylebox_override("fill", _energy_fill_style)
	bot_vbox.add_child(_energy_bar)

	var hints_row := HBoxContainer.new()
	hints_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hints_row.add_theme_constant_override("separation", 18)
	bot_vbox.add_child(hints_row)

	_nitro_hint = _make_label("[Leertaste] Nitro (25%)", 15, Color(0.6, 0.7, 0.8))
	_shoot_hint = _make_label("[F / E] Schuss (30%)", 15, Color(0.6, 0.7, 0.8))
	_special_hint = _make_label("[Q / Shift] Spezialkraft (100%)", 15, Color(0.6, 0.7, 0.8))
	hints_row.add_child(_nitro_hint)
	hints_row.add_child(_shoot_hint)
	hints_row.add_child(_special_hint)

	# --- Center Countdown & Event Banner ---
	_countdown_label = _make_label("3", 92, Color(1.0, 0.9, 0.2))
	_countdown_label.set_anchors_preset(Control.PRESET_CENTER)
	_countdown_label.offset_left = -200
	_countdown_label.offset_right = 200
	_countdown_label.offset_top = -80
	_countdown_label.offset_bottom = 80
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(_countdown_label)

	_event_label = _make_label("", 32, Color.WHITE)
	_event_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_event_label.offset_left = -350
	_event_label.offset_right = 350
	_event_label.offset_top = 115
	_event_label.offset_bottom = 170
	_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_event_label.visible = false
	root.add_child(_event_label)

	# --- Pause Overlay ---
	_pause_panel = _make_panel(Color(0.05, 0.10, 0.18, 0.92))
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	_pause_panel.offset_left = -180
	_pause_panel.offset_right = 180
	_pause_panel.offset_top = -140
	_pause_panel.offset_bottom = 140
	_pause_panel.visible = false
	root.add_child(_pause_panel)

	var p_vbox := VBoxContainer.new()
	p_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	p_vbox.add_theme_constant_override("separation", 14)
	_pause_panel.add_child(p_vbox)

	var p_title := _make_label("PAUSE", 34, Color(1.0, 0.88, 0.2))
	p_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_vbox.add_child(p_title)

	var btn_resume := Button.new()
	btn_resume.text = "Weiterfahren"
	btn_resume.custom_minimum_size = Vector2(220, 42)
	btn_resume.pressed.connect(func(): emit_signal("resume_requested"))
	p_vbox.add_child(btn_resume)

	var btn_restart := Button.new()
	btn_restart.text = "Rennen neu starten"
	btn_restart.custom_minimum_size = Vector2(220, 42)
	btn_restart.pressed.connect(func(): emit_signal("restart_requested"))
	p_vbox.add_child(btn_restart)

	var btn_menu := Button.new()
	btn_menu.text = "Hauptmenue"
	btn_menu.custom_minimum_size = Vector2(220, 42)
	btn_menu.pressed.connect(func(): emit_signal("menu_requested"))
	p_vbox.add_child(btn_menu)

	# --- Finish Overlay ---
	_finish_panel = _make_panel(Color(0.05, 0.12, 0.22, 0.94))
	_finish_panel.set_anchors_preset(Control.PRESET_CENTER)
	_finish_panel.offset_left = -250
	_finish_panel.offset_right = 250
	_finish_panel.offset_top = -190
	_finish_panel.offset_bottom = 190
	_finish_panel.visible = false
	root.add_child(_finish_panel)

	var f_vbox := VBoxContainer.new()
	f_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	f_vbox.add_theme_constant_override("separation", 14)
	_finish_panel.add_child(f_vbox)

	_finish_title = _make_label("ZIEL ERREICHT!", 34, Color(1.0, 0.88, 0.18))
	_finish_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	f_vbox.add_child(_finish_title)

	_finish_list = _make_label("", 20, Color.WHITE)
	_finish_list.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	f_vbox.add_child(_finish_list)

	var f_btns := HBoxContainer.new()
	f_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	f_btns.add_theme_constant_override("separation", 14)
	f_vbox.add_child(f_btns)

	var f_again := Button.new()
	f_again.text = "Nochmal fahren"
	f_again.custom_minimum_size = Vector2(180, 44)
	f_again.pressed.connect(func(): emit_signal("restart_requested"))
	f_btns.add_child(f_again)

	var f_menu := Button.new()
	f_menu.text = "Hauptmenue"
	f_menu.custom_minimum_size = Vector2(180, 44)
	f_menu.pressed.connect(func(): emit_signal("menu_requested"))
	f_btns.add_child(f_menu)


func set_track_name(t_name: String) -> void:
	if _track_label:
		_track_label.text = t_name


func show_countdown(text: String) -> void:
	_countdown_label.visible = true
	_countdown_label.text = text


func hide_countdown() -> void:
	_countdown_label.visible = false


func show_event_banner(text: String, color: Color = Color.WHITE) -> void:
	_event_label.text = text
	_event_label.modulate = color
	_event_label.visible = true
	_event_timer = 2.0


func set_paused(is_paused: bool) -> void:
	_pause_panel.visible = is_paused


func update_state(player, total_racers: int, race_time: float) -> void:
	_lap_label.text = "Runde %d / %d" % [player.current_lap, GameData.TOTAL_LAPS]
	_time_label.text = "Zeit: %s" % _format_time(race_time)
	_place_label.text = "%d. / %d" % [player.placement, total_racers]

	var kmh := int(absf(player.current_speed) * 3.6)
	_speed_label.text = "%d km/h" % kmh

	_energy_bar.value = player.energy
	_energy_text.text = "ENERGIE: %d%%" % int(player.energy)

	# Color energy bar gold when full
	if player.energy >= GameData.MAX_ENERGY:
		_energy_fill_style.bg_color = Color(1.0, 0.84, 0.14)
	elif player.energy >= GameData.SHOOT_ENERGY_COST:
		_energy_fill_style.bg_color = Color(0.24, 0.85, 1.0)
	else:
		_energy_fill_style.bg_color = Color(0.32, 0.56, 0.78)

	_nitro_hint.modulate = Color(0.3, 0.95, 1.0) if player.can_use_nitro() else Color(0.5, 0.55, 0.62)
	_shoot_hint.modulate = Color(1.0, 0.45, 0.8) if player.can_shoot() else Color(0.5, 0.55, 0.62)
	_special_hint.modulate = Color(1.0, 0.88, 0.18) if player.can_use_special() else Color(0.5, 0.55, 0.62)

	if player.stun_timer > 0.0:
		_ability_status_label.text = "GETROFFEN! %.1fs" % player.stun_timer
		_ability_status_label.modulate = Color(1.0, 0.3, 0.3)
	elif player.special_timer > 0.0:
		_ability_status_label.text = "SPEZIALKRAFT (2x): %.1fs" % player.special_timer
		_ability_status_label.modulate = Color(1.0, 0.88, 0.18)
	elif player.nitro_timer > 0.0:
		_ability_status_label.text = "NITRO: %.1fs" % player.nitro_timer
		_ability_status_label.modulate = Color(0.3, 0.95, 1.0)
	else:
		_ability_status_label.text = ""


func show_finish_screen(player_place: int, player_time: float, racers: Array) -> void:
	_finish_title.text = "ZIEL! %d. PLATZ (%s)" % [player_place, _format_time(player_time)]

	var sorted := racers.duplicate()
	sorted.sort_custom(func(a, b): return a.placement < b.placement)

	var lines: Array[String] = []
	for r in sorted:
		var tag := " (DU)" if r.is_player else ""
		var time_str := _format_time(r.finish_time) if r.finished else "faehrt noch..."
		lines.append("%d. %s%s  -  %s" % [r.placement, r.racer_name, tag, time_str])
	_finish_list.text = "\n".join(lines)
	_finish_panel.visible = true


func _format_time(seconds: float) -> String:
	var mins := int(seconds) / 60
	var secs := fmod(seconds, 60.0)
	return "%02d:%04.1f" % [mins, secs]


func _make_panel(bg: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = 12
	sb.corner_radius_top_right = 12
	sb.corner_radius_bottom_left = 12
	sb.corner_radius_bottom_right = 12
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_label(txt: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 3)
	return l
