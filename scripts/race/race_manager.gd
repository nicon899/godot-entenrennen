extends Node3D

const TrackBuilderScript = preload("res://scripts/race/track_builder.gd")
const RacerScript = preload("res://scripts/gameplay/racer.gd")

@onready var hud = $RaceHUD
@onready var camera: Camera3D = $ChaseCamera

var _track_curve: Curve3D
var _track_length: float = 1.0
var _racers: Array = []
var _player_racer = null
var _projectiles_root: Node3D

var _countdown_timer: float = 3.5
var _race_running: bool = false
var _race_time: float = 0.0
var _results: Array = []
var _paused: bool = false


func _ready() -> void:
	_projectiles_root = Node3D.new()
	_projectiles_root.name = "Projectiles"
	add_child(_projectiles_root)

	var track_data = GameData.get_selected_track()
	var built := TrackBuilderScript.build_track(self, track_data)
	_track_curve = built["curve"]
	_track_length = built["length"]

	_spawn_racers(track_data)
	_snap_camera_to_player()

	if hud:
		hud.set_track_name(track_data.display_name)
		hud.restart_requested.connect(_on_restart_requested)
		hud.menu_requested.connect(_on_menu_requested)
		hud.resume_requested.connect(_on_resume_requested)


func _spawn_racers(track_data) -> void:
	var racers_root := Node3D.new()
	racers_root.name = "Racers"
	add_child(racers_root)

	var player_duck = GameData.get_selected_duck()
	var player_boat = GameData.get_selected_boat()

	# Build roster: player + 3 AI ducks
	var roster: Array[Dictionary] = [
		{"is_player": true, "duck": player_duck, "boat": player_boat}
	]

	var ai_ducks: Array = []
	for d in GameData.ducks:
		if d.id != player_duck.id:
			ai_ducks.append(d)

	for i in range(3):
		var ai_duck = ai_ducks[i % ai_ducks.size()]
		var ai_boat = GameData.boats[(GameData.selected_boat_index + i + 1) % GameData.boats.size()]
		roster.append({"is_player": false, "duck": ai_duck, "boat": ai_boat})

	# Place on 2x2 starting grid just behind start line
	var grid_offsets: Array[Vector2] = [
		Vector2(-2.6, -4.5),
		Vector2(2.6, -4.5),
		Vector2(-2.6, -9.5),
		Vector2(2.6, -9.5),
	]

	for idx in range(roster.size()):
		var entry := roster[idx]
		var racer := RacerScript.new()
		racer.setup(entry["is_player"], entry["duck"], entry["boat"], _track_curve, track_data.track_width, _projectiles_root)
		racers_root.add_child(racer)

		var back_dist := fmod(_track_length + grid_offsets[idx].y, _track_length)
		var pos := _track_curve.sample_baked(back_dist)
		var look_pos := _track_curve.sample_baked(fmod(back_dist + 4.0, _track_length))
		var forward := (look_pos - pos).normalized()
		var right := forward.cross(Vector3.UP).normalized()

		var spawn_pos := pos + right * grid_offsets[idx].x
		spawn_pos.y = 0.0
		racer.look_at_from_position(spawn_pos, spawn_pos + forward, Vector3.UP)

		racer.lap_changed.connect(_on_racer_lap_changed)
		racer.finished_race.connect(_on_racer_finished)
		racer.status_event.connect(_on_racer_status_event)

		_racers.append(racer)
		if entry["is_player"]:
			_player_racer = racer

	for r in _racers:
		r.all_racers = _racers


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("pause_race"):
		_toggle_pause()

	if _paused:
		return

	if not _race_running:
		_countdown_timer -= delta
		if hud:
			if _countdown_timer > 2.5:
				hud.show_countdown("3")
			elif _countdown_timer > 1.5:
				hud.show_countdown("2")
			elif _countdown_timer > 0.5:
				hud.show_countdown("1")
			else:
				hud.show_countdown("LOS!")
		if _countdown_timer <= 0.0:
			_start_race()
	else:
		_race_time += delta
		_update_placements()

	_update_camera(delta)
	_update_hud()


func _start_race() -> void:
	_race_running = true
	for r in _racers:
		r.race_started = true
	if hud:
		hud.hide_countdown()
		hud.show_event_banner("AUF DIE PLAETZE - LOS!", Color(0.25, 0.95, 0.45))


func _update_placements() -> void:
	var sorted := _racers.duplicate()
	sorted.sort_custom(func(a, b):
		if a.finished and b.finished:
			return a.finish_time < b.finish_time
		if a.finished != b.finished:
			return a.finished
		return a.total_progress > b.total_progress
	)
	for i in range(sorted.size()):
		sorted[i].placement = i + 1


func _snap_camera_to_player() -> void:
	if _player_racer == null or camera == null:
		return
	var back: Vector3 = _player_racer.global_transform.basis.z
	var target_pos: Vector3 = _player_racer.global_position + back * 9.5 + Vector3(0, 4.8, 0)
	camera.global_position = target_pos
	camera.look_at(_player_racer.global_position + Vector3(0, 1.2, 0), Vector3.UP)


func _update_camera(delta: float) -> void:
	if _player_racer == null or camera == null:
		return

	var back: Vector3 = _player_racer.global_transform.basis.z
	back.y = 0.0
	back = back.normalized()

	var boost_pull := 0.0
	var target_fov := 68.0
	if _player_racer.special_timer > 0.0:
		boost_pull = 1.6
		target_fov = 82.0
	elif _player_racer.nitro_timer > 0.0:
		boost_pull = 1.0
		target_fov = 76.0

	var desired_pos: Vector3 = _player_racer.global_position + back * (9.2 + boost_pull) + Vector3(0, 4.6, 0)
	camera.global_position = camera.global_position.lerp(desired_pos, minf(1.0, delta * 7.5))

	var look_target: Vector3 = _player_racer.global_position - back * 4.0 + Vector3(0, 1.3, 0)
	if _player_racer.stun_timer > 0.0:
		look_target += Vector3(randf_range(-0.35, 0.35), randf_range(-0.25, 0.25), 0.0)

	camera.look_at(look_target, Vector3.UP)
	camera.fov = lerpf(camera.fov, target_fov, minf(1.0, delta * 6.0))


func _update_hud() -> void:
	if hud == null or _player_racer == null:
		return
	hud.update_state(_player_racer, _racers.size(), _race_time)


func _on_racer_lap_changed(racer, new_lap: int) -> void:
	if racer == _player_racer and hud:
		if new_lap == GameData.TOTAL_LAPS:
			hud.show_event_banner("LETZTE RUNDE!", Color(1.0, 0.82, 0.15))
		else:
			hud.show_event_banner("RUNDE %d / %d" % [new_lap, GameData.TOTAL_LAPS], Color(0.4, 0.9, 1.0))


func _on_racer_finished(racer) -> void:
	racer.finish_time = _race_time
	_results.append(racer)
	if racer == _player_racer and hud:
		_update_placements()
		hud.show_finish_screen(_player_racer.placement, _race_time, _racers)


func _on_racer_status_event(racer, message: String) -> void:
	if racer == _player_racer and hud:
		var col := Color(1.0, 0.88, 0.2)
		if message.contains("-3s"):
			col = Color(1.0, 0.3, 0.3)
		elif message.contains("NITRO"):
			col = Color(0.25, 0.92, 1.0)
		hud.show_event_banner(message, col)


func _toggle_pause() -> void:
	if _player_racer != null and _player_racer.finished:
		return
	_paused = not _paused
	get_tree().paused = _paused
	if hud:
		hud.set_paused(_paused)


func _on_resume_requested() -> void:
	_paused = false
	get_tree().paused = false
	if hud:
		hud.set_paused(false)


func _on_restart_requested() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_menu_requested() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
