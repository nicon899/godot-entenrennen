extends CanvasLayer

signal restart_requested
signal menu_requested
signal resume_requested
signal pause_requested
signal touch_turbo
signal touch_simple_shot
signal touch_homing_shot
signal touch_special

const TouchControlsScript = preload("res://scripts/ui/touch_controls.gd")
const MinimapScript = preload("res://scripts/ui/minimap.gd")

const COL_NAVY := Color(0.08, 0.17, 0.30)
const COL_CARD := Color(0.98, 0.97, 0.93, 0.96)
const COL_CARD_BORDER := Color(0.84, 0.80, 0.70)
const COL_GOLD := Color(1.0, 0.80, 0.14)
const COL_GOLD_DARK := Color(0.84, 0.54, 0.05)
const COL_OCEAN := Color(0.10, 0.56, 0.84)
const COL_OCEAN_DARK := Color(0.06, 0.38, 0.62)

var _track_label: Label
var _lap_label: Label
var _time_label: Label
var _place_label: Label
var _total_label: Label
var _surface_label: Label

var _energy_bar: ProgressBar
var _energy_fill_style: StyleBoxFlat
var _active_badge: Label
var _hints_row: HBoxContainer
var _nitro_hint: Label
var _simple_shot_hint: Label
var _homing_shot_hint: Label
var _special_hint: Label
var _touch_controls: Control

var _countdown_label: Label
var _event_label: Label
var _event_timer: float = 0.0
var _pulse_time: float = 0.0

var _pause_panel: PanelContainer
var _pause_restart_btn: Button
var _touch_toggle_btn: Button
var _minimap_pause_btn: Button
var _minimap: RaceMinimap
var _minimap_toggle_btn: Button
var _finish_panel: PanelContainer
var _finish_title: Label
var _finish_list: Label
var _finish_again_btn: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _process(delta: float) -> void:
	_pulse_time += delta
	if _pause_panel and _pause_panel.visible and Input.is_action_just_pressed("pause_race"):
		emit_signal("resume_requested")
		return
	if _event_timer > 0.0:
		_event_timer -= delta
		if _event_timer <= 0.0:
			_event_label.visible = false
		elif _event_timer < 0.45:
			_event_label.modulate.a = _event_timer / 0.45


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- Top-Left: Lap & Time ---
	var top_left := _make_pill(Color(0.08, 0.17, 0.30, 0.80), Color(0.20, 0.38, 0.58, 0.9), 16, 18, 10)
	top_left.position = Vector2(22, 18)
	root.add_child(top_left)

	var tl_vbox := VBoxContainer.new()
	tl_vbox.add_theme_constant_override("separation", 2)
	top_left.add_child(tl_vbox)

	_track_label = _make_outline_label("Entensee-Lagune", 13, Color(0.75, 0.92, 1.0), 2)
	_lap_label = _make_outline_label("Runde 1 / 3", 24, Color.WHITE, 4)
	_time_label = _make_outline_label("00:00", 16, Color(0.95, 0.94, 0.86), 2)
	tl_vbox.add_child(_track_label)
	tl_vbox.add_child(_lap_label)
	tl_vbox.add_child(_time_label)

	# --- Top-Left below Lap Card: Semi-transparent Toggleable Minimap ---
	_minimap = MinimapScript.new()
	_minimap.position = Vector2(22, 126)
	_minimap.size = Vector2(174, 174)
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.visible = GameData.minimap_visible
	root.add_child(_minimap)

	_minimap_toggle_btn = Button.new()
	_minimap_toggle_btn.position = Vector2(22, 304) if GameData.minimap_visible else Vector2(22, 126)
	_minimap_toggle_btn.custom_minimum_size = Vector2(86, 26)
	_minimap_toggle_btn.add_theme_font_size_override("font_size", 12)
	_minimap_toggle_btn.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.92))
	_minimap_toggle_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	var mm_sb := StyleBoxFlat.new()
	mm_sb.bg_color = Color(0.06, 0.14, 0.25, 0.56)
	mm_sb.border_color = Color(0.45, 0.72, 0.92, 0.58)
	mm_sb.border_width_left = 1
	mm_sb.border_width_right = 1
	mm_sb.border_width_top = 1
	mm_sb.border_width_bottom = 2
	mm_sb.corner_radius_top_left = 8
	mm_sb.corner_radius_top_right = 8
	mm_sb.corner_radius_bottom_left = 8
	mm_sb.corner_radius_bottom_right = 8
	_minimap_toggle_btn.add_theme_stylebox_override("normal", mm_sb)
	var mm_sb_h := mm_sb.duplicate()
	mm_sb_h.bg_color = Color(0.10, 0.24, 0.42, 0.72)
	_minimap_toggle_btn.add_theme_stylebox_override("hover", mm_sb_h)
	_minimap_toggle_btn.add_theme_stylebox_override("pressed", mm_sb_h)
	_minimap_toggle_btn.focus_mode = Control.FOCUS_NONE
	_minimap_toggle_btn.pressed.connect(_on_toggle_minimap)
	root.add_child(_minimap_toggle_btn)
	_refresh_minimap_toggle_ui()

	# --- Top-Right: Big Arcade Placement ---
	var tr_vbox := VBoxContainer.new()
	tr_vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_vbox.offset_left = -220
	tr_vbox.offset_top = 14
	tr_vbox.offset_right = -24
	tr_vbox.offset_bottom = 130
	tr_vbox.add_theme_constant_override("separation", 0)
	root.add_child(tr_vbox)

	var place_row := HBoxContainer.new()
	place_row.alignment = BoxContainer.ALIGNMENT_END
	place_row.add_theme_constant_override("separation", 4)
	tr_vbox.add_child(place_row)

	_place_label = _make_outline_label("1.", 56, COL_GOLD, 8)
	_total_label = _make_outline_label("/ 12", 24, Color(0.92, 0.96, 1.0), 5)
	_total_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	place_row.add_child(_place_label)
	place_row.add_child(_total_label)

	_surface_label = _make_outline_label("", 17, Color(0.35, 0.96, 1.0), 4)
	_surface_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr_vbox.add_child(_surface_label)

	# --- Bottom-Center: Clean Energy Bar & Action Pills ---
	var bot_holder := VBoxContainer.new()
	bot_holder.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bot_holder.offset_left = -295
	bot_holder.offset_right = 295
	bot_holder.offset_top = -114
	bot_holder.offset_bottom = -16
	bot_holder.add_theme_constant_override("separation", 6)
	root.add_child(bot_holder)

	_active_badge = _make_outline_label("", 18, COL_GOLD, 4)
	_active_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bot_holder.add_child(_active_badge)

	var bar_card := _make_pill(Color(0.08, 0.17, 0.30, 0.82), Color(0.24, 0.44, 0.66, 0.9), 16, 14, 10)
	bot_holder.add_child(bar_card)

	var bar_vbox := VBoxContainer.new()
	bar_vbox.add_theme_constant_override("separation", 7)
	bar_card.add_child(bar_vbox)

	_energy_bar = ProgressBar.new()
	_energy_bar.min_value = 0.0
	_energy_bar.max_value = GameData.MAX_ENERGY
	_energy_bar.value = 0.0
	_energy_bar.show_percentage = false
	_energy_bar.custom_minimum_size = Vector2(0, 20)

	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = Color(0.05, 0.11, 0.20)
	bg_style.corner_radius_top_left = 10
	bg_style.corner_radius_top_right = 10
	bg_style.corner_radius_bottom_left = 10
	bg_style.corner_radius_bottom_right = 10
	_energy_bar.add_theme_stylebox_override("background", bg_style)

	_energy_fill_style = StyleBoxFlat.new()
	_energy_fill_style.bg_color = Color(0.24, 0.84, 1.0)
	_energy_fill_style.corner_radius_top_left = 10
	_energy_fill_style.corner_radius_top_right = 10
	_energy_fill_style.corner_radius_bottom_left = 10
	_energy_fill_style.corner_radius_bottom_right = 10
	_energy_bar.add_theme_stylebox_override("fill", _energy_fill_style)
	bar_vbox.add_child(_energy_bar)

	_hints_row = HBoxContainer.new()
	_hints_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_hints_row.add_theme_constant_override("separation", 18)
	bar_vbox.add_child(_hints_row)

	_nitro_hint = _make_outline_label("Leertaste · Turbo", 13, Color(0.75, 0.85, 0.95), 2)
	_simple_shot_hint = _make_outline_label("F · Schuss", 13, Color(0.75, 0.85, 0.95), 2)
	_homing_shot_hint = _make_outline_label("R · Zielschuss", 13, Color(0.75, 0.85, 0.95), 2)
	_special_hint = _make_outline_label("Q · Spezial", 13, Color(0.75, 0.85, 0.95), 2)
	_hints_row.add_child(_nitro_hint)
	_hints_row.add_child(_simple_shot_hint)
	_hints_row.add_child(_homing_shot_hint)
	_hints_row.add_child(_special_hint)

	# --- Mobile Touch Controls (auto-shown on touch/mobile browsers) ---
	_touch_controls = TouchControlsScript.new()
	_touch_controls.turbo_pressed.connect(func(): emit_signal("touch_turbo"))
	_touch_controls.simple_shot_pressed.connect(func(): emit_signal("touch_simple_shot"))
	_touch_controls.homing_shot_pressed.connect(func(): emit_signal("touch_homing_shot"))
	_touch_controls.special_pressed.connect(func(): emit_signal("touch_special"))
	_touch_controls.pause_pressed.connect(func(): emit_signal("pause_requested"))
	root.add_child(_touch_controls)

	# --- Center Countdown & Event Pop-in ---
	_countdown_label = _make_outline_label("3", 96, COL_GOLD, 10)
	_countdown_label.set_anchors_preset(Control.PRESET_CENTER)
	_countdown_label.offset_left = -220
	_countdown_label.offset_right = 220
	_countdown_label.offset_top = -85
	_countdown_label.offset_bottom = 85
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(_countdown_label)

	_event_label = _make_outline_label("", 36, Color.WHITE, 7)
	_event_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_event_label.offset_left = -360
	_event_label.offset_right = 360
	_event_label.offset_top = 96
	_event_label.offset_bottom = 156
	_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_event_label.visible = false
	root.add_child(_event_label)

	# --- Pause Card (warm cream maritime style) ---
	_pause_panel = _make_pill(COL_CARD, COL_CARD_BORDER, 20, 24, 20)
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	_pause_panel.offset_left = -165
	_pause_panel.offset_right = 165
	_pause_panel.offset_top = -165
	_pause_panel.offset_bottom = 165
	_pause_panel.visible = false
	root.add_child(_pause_panel)

	var p_vbox := VBoxContainer.new()
	p_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	p_vbox.add_theme_constant_override("separation", 10)
	_pause_panel.add_child(p_vbox)

	var p_title := Label.new()
	p_title.text = "Pause"
	p_title.add_theme_font_size_override("font_size", 32)
	p_title.add_theme_color_override("font_color", COL_NAVY)
	p_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_vbox.add_child(p_title)

	p_vbox.add_child(_make_menu_button("Weiter", COL_GOLD, COL_GOLD_DARK, COL_NAVY, func(): emit_signal("resume_requested")))
	_touch_toggle_btn = _make_menu_button(_get_touch_btn_text(), Color(0.89, 0.87, 0.82), COL_CARD_BORDER, COL_NAVY, _on_toggle_touch_mode)
	p_vbox.add_child(_touch_toggle_btn)
	_minimap_pause_btn = _make_menu_button(_get_minimap_btn_text(), Color(0.89, 0.87, 0.82), COL_CARD_BORDER, COL_NAVY, _on_toggle_minimap)
	p_vbox.add_child(_minimap_pause_btn)
	_pause_restart_btn = _make_menu_button("Neu starten", COL_OCEAN, COL_OCEAN_DARK, Color.WHITE, func(): emit_signal("restart_requested"))
	p_vbox.add_child(_pause_restart_btn)
	p_vbox.add_child(_make_menu_button("Hauptmenü", Color(0.89, 0.87, 0.82), COL_CARD_BORDER, COL_NAVY, func(): emit_signal("menu_requested")))

	# --- Finish Podium Card ---
	_finish_panel = _make_pill(COL_CARD, COL_CARD_BORDER, 22, 24, 20)
	_finish_panel.set_anchors_preset(Control.PRESET_CENTER)
	_finish_panel.offset_left = -255
	_finish_panel.offset_right = 255
	_finish_panel.offset_top = -245
	_finish_panel.offset_bottom = 245
	_finish_panel.visible = false
	root.add_child(_finish_panel)

	var f_vbox := VBoxContainer.new()
	f_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	f_vbox.add_theme_constant_override("separation", 12)
	_finish_panel.add_child(f_vbox)

	_finish_title = Label.new()
	_finish_title.text = "Im Ziel!"
	_finish_title.add_theme_font_size_override("font_size", 32)
	_finish_title.add_theme_color_override("font_color", COL_NAVY)
	_finish_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	f_vbox.add_child(_finish_title)

	var f_scroll := ScrollContainer.new()
	f_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	f_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	f_vbox.add_child(f_scroll)

	_finish_list = Label.new()
	_finish_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_finish_list.add_theme_font_size_override("font_size", 16)
	_finish_list.add_theme_color_override("font_color", COL_NAVY)
	_finish_list.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	f_scroll.add_child(_finish_list)

	var f_btns := HBoxContainer.new()
	f_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	f_btns.add_theme_constant_override("separation", 12)
	f_vbox.add_child(f_btns)

	_finish_again_btn = _make_menu_button("Nochmal!", COL_GOLD, COL_GOLD_DARK, COL_NAVY, func(): emit_signal("restart_requested"))
	_finish_again_btn.custom_minimum_size = Vector2(180, 44)
	f_btns.add_child(_finish_again_btn)

	var b_menu := _make_menu_button("Hauptmenü", COL_OCEAN, COL_OCEAN_DARK, Color.WHITE, func(): emit_signal("menu_requested"))
	b_menu.custom_minimum_size = Vector2(180, 44)
	f_btns.add_child(b_menu)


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
	_event_timer = 1.65


func setup_minimap(track_curve: Curve3D, track_length: float, racers: Array, player_racer) -> void:
	if _minimap:
		_minimap.setup(track_curve, track_length, racers, player_racer)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M:
		_on_toggle_minimap()


func _get_minimap_btn_text() -> String:
	return "Mini-Map: AN" if GameData.minimap_visible else "Mini-Map: AUS"


func _on_toggle_minimap() -> void:
	GameData.minimap_visible = not GameData.minimap_visible
	if _minimap:
		_minimap.visible = GameData.minimap_visible
	_refresh_minimap_toggle_ui()


func _refresh_minimap_toggle_ui() -> void:
	if _minimap_toggle_btn:
		_minimap_toggle_btn.text = "Karte ausblenden (M)" if GameData.minimap_visible else "Karte (M)"
		_minimap_toggle_btn.position = Vector2(22, 304) if GameData.minimap_visible else Vector2(22, 126)
	if _minimap_pause_btn:
		_minimap_pause_btn.text = _get_minimap_btn_text()


func set_paused(is_paused: bool, can_restart: bool = true) -> void:
	_pause_panel.visible = is_paused
	if _pause_restart_btn:
		_pause_restart_btn.visible = can_restart
	if is_paused and _touch_toggle_btn:
		_touch_toggle_btn.text = _get_touch_btn_text()
	if is_paused and _minimap_pause_btn:
		_minimap_pause_btn.text = _get_minimap_btn_text()


func _get_touch_btn_text() -> String:
	return "Touch-Steuerung: AN" if GameData.touch_mode else "Touch-Steuerung: AUS"


func _on_toggle_touch_mode() -> void:
	GameData.touch_mode = not GameData.touch_mode
	if _touch_controls:
		_touch_controls.set_touch_enabled(GameData.touch_mode)
	if _touch_toggle_btn:
		_touch_toggle_btn.text = _get_touch_btn_text()


func update_state(player, total_racers: int, race_time: float) -> void:
	_lap_label.text = "Runde %d / %d" % [player.current_lap, GameData.TOTAL_LAPS]
	_time_label.text = _format_time(race_time)
	_place_label.text = "%d." % player.placement
	_total_label.text = "/ %d" % total_racers

	# Sync mobile touch controls <-> player
	if _touch_controls:
		var t_on: bool = _touch_controls.is_enabled
		_hints_row.visible = not t_on
		player.touch_active = t_on
		if t_on:
			player.touch_steer = _touch_controls.steer_value
			player.touch_brake = _touch_controls.brake_held
			_touch_controls.update_ability_states(player)

	var surf_txt: String = player.get_active_surface_label()
	_surface_label.text = surf_txt
	if surf_txt == "Strömung!":
		_surface_label.modulate = Color(0.28, 0.96, 1.0)
	else:
		_surface_label.modulate = Color(1.0, 0.72, 0.38)

	_energy_bar.value = player.energy

	if player.energy >= GameData.MAX_ENERGY:
		var glow := 0.85 + sin(_pulse_time * 8.0) * 0.15
		_energy_fill_style.bg_color = Color(1.0, 0.82 * glow + 0.10, 0.12)
	elif player.energy >= GameData.HOMING_SHOOT_ENERGY_COST:
		_energy_fill_style.bg_color = Color(0.22, 0.84, 1.0)
	else:
		_energy_fill_style.bg_color = Color(0.32, 0.56, 0.78)

	_nitro_hint.modulate = Color(0.32, 0.96, 1.0) if player.can_use_nitro() else Color(0.55, 0.62, 0.72, 0.6)
	_simple_shot_hint.modulate = Color(0.50, 0.94, 1.0) if player.can_shoot_simple() else Color(0.55, 0.62, 0.72, 0.6)
	_homing_shot_hint.modulate = Color(1.0, 0.48, 0.82) if player.can_shoot_homing() else Color(0.55, 0.62, 0.72, 0.6)
	_special_hint.text = "Q · %s" % player.duck_data.special_name
	_special_hint.modulate = COL_GOLD if player.can_use_special() else Color(0.55, 0.62, 0.72, 0.6)

	var spec_status: String = player.get_active_special_status()
	if not spec_status.is_empty():
		_active_badge.text = spec_status
		_active_badge.modulate = COL_GOLD
	elif player.mini_timer > 0.0:
		_active_badge.text = "Mini-Quak"
		_active_badge.modulate = Color(1.0, 0.50, 0.92)
	elif player.nitro_timer > 0.0:
		_active_badge.text = "Turbo!"
		_active_badge.modulate = Color(0.30, 0.96, 1.0)
	else:
		_active_badge.text = ""


func show_finish_screen(player_place: int, player_time: float, racers: Array, can_restart: bool = true) -> void:
	_finish_title.text = "%d. Platz!  (%s)" % [player_place, _format_time(player_time)]

	var sorted := racers.duplicate()
	sorted.sort_custom(func(a, b): return a.placement < b.placement)

	var lines: Array[String] = []
	for r in sorted:
		var tag := "  (Du)" if r.is_player else ("  (Online)" if (NetworkManager.is_multiplayer and r.is_human) else "")
		var time_str := _format_time(r.finish_time) if r.finished else "unterwegs"
		lines.append("%2d.  %s%s   ·   %s" % [r.placement, r.racer_name, tag, time_str])
	_finish_list.text = "\n".join(lines)
	if _finish_again_btn:
		_finish_again_btn.visible = can_restart
	_finish_panel.visible = true


func _format_time(seconds: float) -> String:
	var mins := int(seconds) / 60
	var secs := int(seconds) % 60
	return "%02d:%02d" % [mins, secs]


func _make_pill(bg: Color, border: Color, radius: int, pad_x: int, pad_y: int) -> PanelContainer:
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


func _make_outline_label(txt: String, font_size: int, color: Color, outline: int = 3) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", COL_NAVY)
	l.add_theme_constant_override("outline_size", outline)
	return l


func _make_menu_button(txt: String, bg: Color, border: Color, text_col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(220, 42)
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", text_col)
	b.add_theme_color_override("font_hover_color", text_col)
	b.add_theme_color_override("font_pressed_color", text_col)

	var n := StyleBoxFlat.new()
	n.bg_color = bg
	n.border_color = border
	n.border_width_bottom = 4
	n.corner_radius_top_left = 12
	n.corner_radius_top_right = 12
	n.corner_radius_bottom_left = 12
	n.corner_radius_bottom_right = 12
	b.add_theme_stylebox_override("normal", n)

	var h := n.duplicate()
	h.bg_color = bg.lightened(0.10)
	b.add_theme_stylebox_override("hover", h)

	var p := n.duplicate()
	p.bg_color = bg.darkened(0.06)
	p.border_width_bottom = 2
	b.add_theme_stylebox_override("pressed", p)

	b.pressed.connect(cb)
	return b
