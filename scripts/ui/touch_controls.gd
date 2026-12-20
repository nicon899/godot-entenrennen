class_name TouchControls
extends Control

signal turbo_pressed
signal simple_shot_pressed
signal homing_shot_pressed
signal special_pressed
signal pause_pressed

const COL_NAVY := Color(0.08, 0.17, 0.30)
const COL_GOLD := Color(1.0, 0.80, 0.14)

var steer_value: float = 0.0
var brake_held: bool = false
var is_enabled: bool = false

var _steer_pad: Panel
var _steer_knob: Panel
var _steer_touch_idx: int = -1
var _steer_mouse_held: bool = false

var _btn_turbo: Button
var _btn_simple: Button
var _btn_homing: Button
var _btn_special: Button
var _btn_brake: Button
var _btn_pause: Button


static func detect_touch_device() -> bool:
	return GameData.touch_mode


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_controls()
	set_touch_enabled(GameData.touch_mode)


func set_touch_enabled(enabled: bool) -> void:
	is_enabled = enabled
	visible = enabled
	if not enabled:
		steer_value = 0.0
		brake_held = false
		_steer_touch_idx = -1
		_steer_mouse_held = false


func _input(event: InputEvent) -> void:
	# Auto-activate touch UI as soon as the user touches the screen
	if event is InputEventScreenTouch and not is_enabled:
		GameData.touch_mode = true
		set_touch_enabled(true)

	if not is_enabled:
		return

	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			if _steer_touch_idx == -1 and _steer_pad.get_global_rect().grow(22.0).has_point(touch.position):
				_steer_touch_idx = touch.index
				_update_steer_from_pos(touch.position)
		else:
			if touch.index == _steer_touch_idx:
				_steer_touch_idx = -1
				steer_value = 0.0
				_update_knob_visual()
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _steer_touch_idx:
			_update_steer_from_pos(drag.position)
	elif event is InputEventMouseButton and _steer_touch_idx == -1:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _steer_pad.get_global_rect().grow(18.0).has_point(mb.position):
					_steer_mouse_held = true
					_update_steer_from_pos(mb.position)
			elif _steer_mouse_held:
				_steer_mouse_held = false
				steer_value = 0.0
				_update_knob_visual()
	elif event is InputEventMouseMotion and _steer_mouse_held and _steer_touch_idx == -1:
		_update_steer_from_pos(event.position)


func _update_steer_from_pos(screen_pos: Vector2) -> void:
	var rect := _steer_pad.get_global_rect()
	var norm_x := ((screen_pos.x - rect.position.x) / maxf(1.0, rect.size.x)) * 2.0 - 1.0
	# In Racer: positive steer = left, negative steer = right
	steer_value = clampf(-norm_x * 1.25, -1.0, 1.0)
	_update_knob_visual()


func _update_knob_visual() -> void:
	if _steer_knob == null or _steer_pad == null:
		return
	var pad_w := _steer_pad.size.x
	var pad_h := _steer_pad.size.y
	var knob_w := _steer_knob.size.x
	var knob_h := _steer_knob.size.y
	var center_x := (pad_w - knob_w) * 0.5
	var travel := (pad_w - knob_w) * 0.42
	_steer_knob.position = Vector2(center_x - steer_value * travel, (pad_h - knob_h) * 0.5)


func update_ability_states(player) -> void:
	if not is_enabled or player == null:
		return
	_set_btn_ready(_btn_turbo, player.can_use_nitro())
	_set_btn_ready(_btn_simple, player.can_shoot_simple())
	_set_btn_ready(_btn_homing, player.can_shoot_homing())
	_set_btn_ready(_btn_special, player.can_use_special())
	_btn_special.text = player.duck_data.special_name


func _set_btn_ready(btn: Button, ready: bool) -> void:
	btn.modulate = Color(1.0, 1.0, 1.0, 0.96) if ready else Color(0.7, 0.75, 0.82, 0.42)


func _build_controls() -> void:
	# --- Top-Center Pause Button (for touch players without Esc key) ---
	_btn_pause = _make_circle_btn("II", 52, Color(0.08, 0.17, 0.30, 0.78), Color.WHITE, 20)
	_btn_pause.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_btn_pause.offset_left = -26
	_btn_pause.offset_right = 26
	_btn_pause.offset_top = 16
	_btn_pause.offset_bottom = 68
	_btn_pause.pressed.connect(func(): emit_signal("pause_pressed"))
	add_child(_btn_pause)

	# --- Bottom-Left: Touch Steering Pad (Tap or Slide Left/Right) ---
	_steer_pad = Panel.new()
	_steer_pad.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_steer_pad.offset_left = 24
	_steer_pad.offset_right = 274
	_steer_pad.offset_top = -132
	_steer_pad.offset_bottom = -24
	_steer_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var pad_style := StyleBoxFlat.new()
	pad_style.bg_color = Color(0.08, 0.17, 0.30, 0.62)
	pad_style.border_color = Color(0.45, 0.78, 1.0, 0.75)
	pad_style.border_width_left = 3
	pad_style.border_width_right = 3
	pad_style.border_width_top = 3
	pad_style.border_width_bottom = 5
	pad_style.corner_radius_top_left = 54
	pad_style.corner_radius_top_right = 54
	pad_style.corner_radius_bottom_left = 54
	pad_style.corner_radius_bottom_right = 54
	_steer_pad.add_theme_stylebox_override("panel", pad_style)
	add_child(_steer_pad)

	# Left & Right directional glyphs inside steering pad
	var left_lbl := Label.new()
	left_lbl.text = "<"
	left_lbl.position = Vector2(26, 30)
	left_lbl.add_theme_font_size_override("font_size", 32)
	left_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	_steer_pad.add_child(left_lbl)

	var right_lbl := Label.new()
	right_lbl.text = ">"
	right_lbl.position = Vector2(204, 30)
	right_lbl.add_theme_font_size_override("font_size", 32)
	right_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	_steer_pad.add_child(right_lbl)

	# Sliding thumb knob
	_steer_knob = Panel.new()
	_steer_knob.size = Vector2(74, 74)
	_steer_knob.position = Vector2(88, 17)
	_steer_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var knob_style := StyleBoxFlat.new()
	knob_style.bg_color = Color(1.0, 0.84, 0.18, 0.90)
	knob_style.border_color = COL_NAVY
	knob_style.border_width_bottom = 3
	knob_style.corner_radius_top_left = 37
	knob_style.corner_radius_top_right = 37
	knob_style.corner_radius_bottom_left = 37
	knob_style.corner_radius_bottom_right = 37
	_steer_knob.add_theme_stylebox_override("panel", knob_style)
	_steer_pad.add_child(_steer_knob)

	# Small optional Brake button just above the steering pad (Auto-Gas is active!)
	_btn_brake = _make_pill_btn("Bremse", 94, 38, Color(0.86, 0.28, 0.24, 0.78), Color.WHITE, 14)
	_btn_brake.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_btn_brake.offset_left = 28
	_btn_brake.offset_right = 122
	_btn_brake.offset_top = -180
	_btn_brake.offset_bottom = -142
	_btn_brake.button_down.connect(func(): brake_held = true)
	_btn_brake.button_up.connect(func(): brake_held = false)
	add_child(_btn_brake)

	# --- Bottom-Right: Ergonomic Arcade Ability Cluster ---
	_btn_turbo = _make_circle_btn("Turbo", 78, Color(0.14, 0.76, 0.96, 0.92), COL_NAVY, 15)
	_btn_turbo.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_turbo.offset_left = -212
	_btn_turbo.offset_right = -134
	_btn_turbo.offset_top = -102
	_btn_turbo.offset_bottom = -24
	_btn_turbo.button_down.connect(func(): emit_signal("turbo_pressed"))
	add_child(_btn_turbo)

	_btn_simple = _make_circle_btn("Schuss", 74, Color(0.32, 0.88, 1.0, 0.90), COL_NAVY, 14)
	_btn_simple.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_simple.offset_left = -236
	_btn_simple.offset_right = -162
	_btn_simple.offset_top = -188
	_btn_simple.offset_bottom = -114
	_btn_simple.button_down.connect(func(): emit_signal("simple_shot_pressed"))
	add_child(_btn_simple)

	_btn_homing = _make_circle_btn("Ziel", 76, Color(0.98, 0.34, 0.72, 0.92), Color.WHITE, 15)
	_btn_homing.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_homing.offset_left = -148
	_btn_homing.offset_right = -72
	_btn_homing.offset_top = -214
	_btn_homing.offset_bottom = -138
	_btn_homing.button_down.connect(func(): emit_signal("homing_shot_pressed"))
	add_child(_btn_homing)

	_btn_special = _make_circle_btn("Spezial", 94, COL_GOLD, COL_NAVY, 13)
	_btn_special.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_special.offset_left = -118
	_btn_special.offset_right = -24
	_btn_special.offset_top = -124
	_btn_special.offset_bottom = -30
	_btn_special.button_down.connect(func(): emit_signal("special_pressed"))
	add_child(_btn_special)


func _make_circle_btn(txt: String, diameter: int, bg: Color, text_col: Color, font_size: int) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(diameter, diameter)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", text_col)
	b.add_theme_color_override("font_hover_color", text_col)
	b.add_theme_color_override("font_pressed_color", text_col)
	b.focus_mode = Control.FOCUS_NONE

	var rad := diameter / 2
	var n := StyleBoxFlat.new()
	n.bg_color = bg
	n.border_color = COL_NAVY
	n.border_width_left = 2
	n.border_width_right = 2
	n.border_width_top = 2
	n.border_width_bottom = 4
	n.corner_radius_top_left = rad
	n.corner_radius_top_right = rad
	n.corner_radius_bottom_left = rad
	n.corner_radius_bottom_right = rad
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", n)

	var p := n.duplicate()
	p.bg_color = bg.darkened(0.14)
	p.border_width_bottom = 2
	b.add_theme_stylebox_override("pressed", p)
	return b


func _make_pill_btn(txt: String, w: int, h: int, bg: Color, text_col: Color, font_size: int) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(w, h)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", text_col)
	b.add_theme_color_override("font_hover_color", text_col)
	b.add_theme_color_override("font_pressed_color", text_col)
	b.focus_mode = Control.FOCUS_NONE

	var n := StyleBoxFlat.new()
	n.bg_color = bg
	n.border_color = COL_NAVY
	n.border_width_bottom = 3
	n.corner_radius_top_left = h / 2
	n.corner_radius_top_right = h / 2
	n.corner_radius_bottom_left = h / 2
	n.corner_radius_bottom_right = h / 2
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", n)
	b.add_theme_stylebox_override("pressed", n)
	return b
