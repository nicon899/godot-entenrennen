class_name RaceMinimap
extends Control

const MAP_PADDING: float = 16.0
const SAMPLE_COUNT: int = 120

var _racers: Array = []
var _player_racer = null
var _track_points: PackedVector2Array = PackedVector2Array()
var _start_pos: Vector2 = Vector2.ZERO
var _start_perp: Vector2 = Vector2.RIGHT

var _bounds_min: Vector2 = Vector2.ZERO
var _scale_factor: float = 1.0
var _draw_offset: Vector2 = Vector2.ZERO
var _ready_to_draw: bool = false
var _bg_style: StyleBoxFlat = null
var _redraw_accum: float = 0.0


func _ready() -> void:
	_bg_style = StyleBoxFlat.new()
	_bg_style.bg_color = Color(0.06, 0.14, 0.25, 0.54)
	_bg_style.border_color = Color(0.45, 0.72, 0.92, 0.58)
	_bg_style.border_width_left = 2
	_bg_style.border_width_right = 2
	_bg_style.border_width_top = 2
	_bg_style.border_width_bottom = 2
	_bg_style.corner_radius_top_left = 14
	_bg_style.corner_radius_top_right = 14
	_bg_style.corner_radius_bottom_left = 14
	_bg_style.corner_radius_bottom_right = 14


func setup(track_curve: Curve3D, track_length: float, racers: Array, player_racer) -> void:
	_racers = racers
	_player_racer = player_racer
	_track_points.clear()
	_ready_to_draw = false

	if track_curve == null or track_length <= 0.1:
		return

	var raw_pts: Array[Vector2] = []
	var min_v := Vector2(INF, INF)
	var max_v := Vector2(-INF, -INF)

	for i in range(SAMPLE_COUNT):
		var d := (float(i) / float(SAMPLE_COUNT)) * track_length
		var p3 := track_curve.sample_baked(d)
		var p2 := Vector2(p3.x, p3.z)
		raw_pts.append(p2)
		min_v.x = minf(min_v.x, p2.x)
		min_v.y = minf(min_v.y, p2.y)
		max_v.x = maxf(max_v.x, p2.x)
		max_v.y = maxf(max_v.y, p2.y)

	var span := max_v - min_v
	var max_span := maxf(1.0, maxf(span.x, span.y))
	var usable := Vector2(
		maxf(20.0, size.x - MAP_PADDING * 2.0),
		maxf(20.0, size.y - MAP_PADDING * 2.0)
	)
	_scale_factor = minf(usable.x, usable.y) / max_span
	_bounds_min = min_v
	var scaled_span := span * _scale_factor
	_draw_offset = (size - scaled_span) * 0.5

	for p2 in raw_pts:
		_track_points.append(_world_to_map(p2))
	if _track_points.size() > 0:
		_track_points.append(_track_points[0]) # Close loop

	var p0 := track_curve.sample_baked(0.0)
	var p1 := track_curve.sample_baked(minf(4.0, track_length * 0.05))
	_start_pos = _world_to_map(Vector2(p0.x, p0.z))
	var fwd2 := (Vector2(p1.x, p1.z) - Vector2(p0.x, p0.z)).normalized()
	_start_perp = Vector2(-fwd2.y, fwd2.x)

	_ready_to_draw = true
	queue_redraw()


func _world_to_map(xz: Vector2) -> Vector2:
	return _draw_offset + (xz - _bounds_min) * _scale_factor


func _process(delta: float) -> void:
	if visible and _ready_to_draw:
		_redraw_accum += delta
		if _redraw_accum >= 0.05: # 20 Hz minimap refresh
			_redraw_accum = 0.0
			queue_redraw()


func _draw() -> void:
	if _bg_style != null:
		draw_style_box(_bg_style, Rect2(Vector2.ZERO, size))

	if not _ready_to_draw or _track_points.size() < 2:
		return

	# Track outline & inner water ribbon
	draw_polyline(_track_points, Color(0.03, 0.09, 0.18, 0.78), 7.5, true)
	draw_polyline(_track_points, Color(0.32, 0.80, 0.96, 0.78), 4.2, true)

	# Start / Finish line tick
	var s_a := _start_pos - _start_perp * 6.5
	var s_b := _start_pos + _start_perp * 6.5
	draw_line(s_a, s_b, Color(1.0, 0.94, 0.45, 0.95), 2.8, true)

	# Opponents (AI + Online rivals)
	for r in _racers:
		if r == null or not is_instance_valid(r) or r == _player_racer:
			continue
		var mp := _world_to_map(Vector2(r.global_position.x, r.global_position.z))
		var col := Color(0.95, 0.42, 0.36, 0.92)
		if r.duck_data != null:
			col = Color(r.duck_data.body_color.r, r.duck_data.body_color.g, r.duck_data.body_color.b, 0.92)
		var is_online_human: bool = NetworkManager.is_multiplayer and r.is_human
		var rad := 4.0 if is_online_human else 3.1
		var border_col := Color(1.0, 1.0, 1.0, 0.95) if is_online_human else Color(0.05, 0.10, 0.18, 0.85)
		draw_circle(mp, rad + 1.1, border_col)
		draw_circle(mp, rad, col)

	# Local player marker (bright golden directional arrow on top!)
	if _player_racer != null and is_instance_valid(_player_racer):
		var pp := _world_to_map(Vector2(_player_racer.global_position.x, _player_racer.global_position.z))
		var fwd3: Vector3 = -_player_racer.global_transform.basis.z
		var dir := Vector2(fwd3.x, fwd3.z)
		if dir.length_squared() < 0.001:
			dir = Vector2(0, -1)
		else:
			dir = dir.normalized()
		var right := Vector2(-dir.y, dir.x)

		var tip := pp + dir * 7.2
		var left_pt := pp - dir * 4.8 - right * 4.8
		var right_pt := pp - dir * 4.8 + right * 4.8
		var poly := PackedVector2Array([tip, left_pt, pp - dir * 2.2, right_pt])
		draw_colored_polygon(poly, Color(1.0, 0.84, 0.14, 0.98))
		var outline := PackedVector2Array([tip, left_pt, pp - dir * 2.2, right_pt, tip])
		draw_polyline(outline, Color(0.06, 0.12, 0.22, 0.95), 1.6, true)
