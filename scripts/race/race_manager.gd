extends Node3D

const TrackBuilderScript = preload("res://scripts/race/track_builder.gd")
const RacerScript = preload("res://scripts/gameplay/racer.gd")
const ProjectileScript = preload("res://scripts/gameplay/projectile.gd")

const SNAPSHOT_INTERVAL: float = 0.05 # 20 Hz compact binary state sync
const INPUT_SEND_INTERVAL: float = 0.05 # 20 Hz client input heartbeat (immediate on change)

const EXTRA_AI_NAMES: Array[String] = [
	"Graf Schnabel",
	"Turbo-Tilda",
	"Käpt'n Platsch",
	"Nixe Nelli",
]

@onready var hud = $RaceHUD
@onready var camera: Camera3D = $ChaseCamera

var _track_curve: Curve3D
var _track_length: float = 1.0
var _racers: Array = []
var _bubbles: Array = []
var _obstacles: Array = []
var _moving_hazards: Array = []
var _snapshot_buf: PackedByteArray = PackedByteArray()
var _player_racer = null
var _projectiles_root: Node3D

var _countdown_timer: float = 3.5
var _waiting_for_players: bool = false
var _race_running: bool = false
var _race_time: float = 0.0
var _paused: bool = false
var _snapshot_accum: float = 0.0
var _input_accum: float = 0.0
var _last_sent_throttle: float = 0.0
var _last_sent_steer: float = 0.0
var _local_finish_shown: bool = false


func _ready() -> void:
	_projectiles_root = Node3D.new()
	_projectiles_root.name = "Projectiles"
	add_child(_projectiles_root)

	var track_data = GameData.get_selected_track()
	var built := TrackBuilderScript.build_track(self, track_data)
	_track_curve = built["curve"]
	_track_length = built["length"]

	if camera:
		camera.far = 420.0 if OS.has_feature("web") else 620.0

	_register_soap_bubbles()
	_obstacles = get_tree().get_nodes_in_group("obstacles")
	_moving_hazards = get_tree().get_nodes_in_group("moving_hazards")
	_spawn_racers(track_data)
	_snapshot_buf.resize(_racers.size() * RacerScript.NET_STATE_BYTES)
	_snap_camera_to_player()

	if NetworkManager.is_multiplayer:
		_waiting_for_players = true
		NetworkManager.host_disconnected.connect(_on_host_disconnected)
		NetworkManager.player_left_mid_race.connect(_on_player_left_mid_race)
		NetworkManager.race_starting.connect(_on_rematch_starting)
		NetworkManager.all_players_loaded.connect(_on_all_players_loaded)

	if hud:
		hud.set_track_name(track_data.display_name)
		hud.setup_minimap(_track_curve, _track_length, _racers, _player_racer)
		if _waiting_for_players:
			hud.show_countdown("...")
		hud.restart_requested.connect(_on_restart_requested)
		hud.menu_requested.connect(_on_menu_requested)
		hud.resume_requested.connect(_on_resume_requested)
		hud.pause_requested.connect(_toggle_pause)
		hud.touch_turbo.connect(func(): _trigger_local_action("nitro"))
		hud.touch_simple_shot.connect(func(): _trigger_local_action("shoot_simple"))
		hud.touch_homing_shot.connect(func(): _trigger_local_action("shoot_homing"))
		hud.touch_special.connect(func(): _trigger_local_action("special"))

	if NetworkManager.is_multiplayer:
		call_deferred("_notify_loaded_deferred")


func _notify_loaded_deferred() -> void:
	NetworkManager.notify_race_scene_loaded()


func _on_all_players_loaded() -> void:
	_waiting_for_players = false
	_countdown_timer = 3.5


func _register_soap_bubbles() -> void:
	_bubbles = get_tree().get_nodes_in_group("soap_bubbles")
	for i in range(_bubbles.size()):
		var b = _bubbles[i]
		b.bubble_index = i
		if NetworkManager.is_multiplayer and NetworkManager.is_host():
			b.collected.connect(_on_bubble_collected)


func _trigger_local_action(action_name: String) -> void:
	if _player_racer == null or not _race_running or _player_racer.finished:
		return
	if NetworkManager.is_multiplayer and not NetworkManager.is_host():
		_rpc_trigger_action.rpc_id(1, action_name)
		return
	_execute_racer_action(_player_racer, action_name)


func _execute_racer_action(racer, action_name: String) -> void:
	if racer == null or racer.finished or not _race_running:
		return
	match action_name:
		"nitro":
			racer.activate_nitro()
		"shoot_simple":
			racer.fire_simple_shot()
		"shoot_homing":
			racer.fire_homing_shot()
		"special":
			racer.activate_special()


func _spawn_racers(track_data) -> void:
	var racers_root := Node3D.new()
	racers_root.name = "Racers"
	add_child(racers_root)

	var ai_cfg := GameData.get_selected_ai_config()
	var roster: Array[Dictionary] = []

	if NetworkManager.is_multiplayer:
		var peer_ids: Array = NetworkManager.players.keys()
		peer_ids.sort()
		var my_id := multiplayer.get_unique_id()
		var used_duck_ids: Dictionary = {}

		for pid in peer_ids:
			var info: Dictionary = NetworkManager.players[pid]
			var d_idx := clampi(int(info.get("duck_index", 0)), 0, GameData.ducks.size() - 1)
			var b_idx := clampi(int(info.get("boat_index", 0)), 0, GameData.boats.size() - 1)
			var duck = GameData.ducks[d_idx]
			var boat = GameData.boats[b_idx]
			var p_name := String(info.get("name", duck.display_name))
			used_duck_ids[duck.id] = true
			roster.append({
				"is_player": (int(pid) == my_id),
				"peer_id": int(pid),
				"duck": duck,
				"boat": boat,
				"name": p_name,
				"show_nametag": (int(pid) != my_id),
			})

		var ai_needed := NetworkManager.get_effective_ai_count()
		if ai_needed > 0:
			var other_ducks: Array = []
			for d in GameData.ducks:
				if not used_duck_ids.has(d.id):
					other_ducks.append(d)
			if other_ducks.is_empty():
				other_ducks = GameData.ducks.duplicate()

			for i in range(ai_needed):
				var ai_duck = other_ducks[i % other_ducks.size()]
				var ai_boat = GameData.boats[(i + 1) % GameData.boats.size()]
				var ai_name: String = ai_duck.display_name
				if i >= other_ducks.size():
					ai_name = EXTRA_AI_NAMES[(i - other_ducks.size()) % EXTRA_AI_NAMES.size()]
				roster.append({
					"is_player": false,
					"peer_id": 0,
					"duck": ai_duck,
					"boat": ai_boat,
					"name": ai_name,
					"show_nametag": false,
				})
	else:
		var player_duck = GameData.get_selected_duck()
		var player_boat = GameData.get_selected_boat()
		roster.append({
			"is_player": true,
			"peer_id": 1,
			"duck": player_duck,
			"boat": player_boat,
			"name": player_duck.display_name,
			"show_nametag": false,
		})

		var other_ducks: Array = []
		for d in GameData.ducks:
			if d.id != player_duck.id:
				other_ducks.append(d)

		var ai_count := GameData.TOTAL_RACERS - 1
		for i in range(ai_count):
			var ai_duck = other_ducks[i % other_ducks.size()]
			var ai_boat = GameData.boats[(GameData.selected_boat_index + i + 1) % GameData.boats.size()]
			var ai_name: String = ai_duck.display_name
			if i >= other_ducks.size():
				ai_name = EXTRA_AI_NAMES[(i - other_ducks.size()) % EXTRA_AI_NAMES.size()]
			roster.append({
				"is_player": false,
				"peer_id": 0,
				"duck": ai_duck,
				"boat": ai_boat,
				"name": ai_name,
				"show_nametag": false,
			})

	var is_client := NetworkManager.is_multiplayer and not NetworkManager.is_host()

	# Place boats in a 3-wide starting grid behind start line
	var col_xs: Array[float] = [-4.6, 0.0, 4.6]
	for idx in range(roster.size()):
		var entry := roster[idx]
		var racer := RacerScript.new()
		racer.setup(
			entry["is_player"],
			entry["duck"],
			entry["boat"],
			track_data,
			_track_curve,
			_projectiles_root,
			ai_cfg,
			entry["name"],
			entry["peer_id"],
			idx,
			is_client,
			entry["show_nametag"]
		)
		racers_root.add_child(racer)

		var row := idx / 3
		var col := idx % 3
		var lateral_x := col_xs[col]
		var back_z := -5.0 - float(row) * 5.2

		var back_dist := fmod(_track_length + back_z, _track_length)
		var pos := _track_curve.sample_baked(back_dist)
		var look_pos := _track_curve.sample_baked(fmod(back_dist + 4.0, _track_length))
		var forward := (look_pos - pos).normalized()
		var right := forward.cross(Vector3.UP).normalized()

		var spawn_pos := pos + right * lateral_x
		spawn_pos.y = pos.y
		racer.water_base_y = pos.y
		racer.look_at_from_position(spawn_pos, spawn_pos + forward, Vector3.UP)

		racer.lap_changed.connect(_on_racer_lap_changed)
		racer.finished_race.connect(_on_racer_finished)
		racer.status_event.connect(_on_racer_status_event)
		racer.special_triggered.connect(_on_racer_special_triggered)
		racer.projectile_spawned.connect(_on_racer_projectile_spawned)

		_racers.append(racer)
		if entry["is_player"]:
			_player_racer = racer

	for r in _racers:
		r.all_racers = _racers
		r.all_obstacles = _obstacles
		r.all_bubbles = _bubbles


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("pause_race"):
		_toggle_pause()

	if _paused and not NetworkManager.is_multiplayer:
		return

	if _waiting_for_players:
		if hud:
			hud.show_countdown("...")
		_update_camera(delta)
		_update_hud()
		return

	if not _race_running:
		if NetworkManager.is_host():
			_countdown_timer -= delta
			if _countdown_timer <= 0.0:
				if NetworkManager.is_multiplayer:
					_rpc_start_race.rpc()
				else:
					_start_race()
		else:
			_countdown_timer = maxf(0.0, _countdown_timer - delta)

		if hud and not _race_running:
			if _countdown_timer > 2.5:
				hud.show_countdown("3")
			elif _countdown_timer > 1.5:
				hud.show_countdown("2")
			elif _countdown_timer > 0.5:
				hud.show_countdown("1")
			else:
				hud.show_countdown("LOS!")

		if NetworkManager.is_multiplayer and NetworkManager.is_host():
			_snapshot_accum += delta
			if _snapshot_accum >= SNAPSHOT_INTERVAL:
				_snapshot_accum = 0.0
				_send_host_snapshot()
	else:
		if NetworkManager.is_host():
			_race_time += delta
			_update_placements()
			if NetworkManager.is_multiplayer:
				_snapshot_accum += delta
				if _snapshot_accum >= SNAPSHOT_INTERVAL:
					_snapshot_accum = 0.0
					_send_host_snapshot()
		else:
			_race_time += delta
			_process_client_input(delta)

	if not _moving_hazards.is_empty():
		for hz in _moving_hazards:
			if is_instance_valid(hz):
				hz.set_synced_time(_race_time)

	_update_camera(delta)
	_update_hud()


func _process_client_input(delta: float) -> void:
	if _player_racer == null or _player_racer.finished or _paused:
		return

	if Input.is_action_just_pressed("special"):
		_rpc_trigger_action.rpc_id(1, "special")
	if Input.is_action_just_pressed("nitro"):
		_rpc_trigger_action.rpc_id(1, "nitro")
	if Input.is_action_just_pressed("shoot_homing"):
		_rpc_trigger_action.rpc_id(1, "shoot_homing")
	if Input.is_action_just_pressed("shoot_simple"):
		_rpc_trigger_action.rpc_id(1, "shoot_simple")

	var throttle := Input.get_axis("brake", "accelerate")
	var steer := Input.get_axis("steer_right", "steer_left")
	if _player_racer.touch_active:
		if absf(_player_racer.touch_steer) > 0.02:
			steer = clampf(_player_racer.touch_steer, -1.0, 1.0)
		if _player_racer.touch_brake:
			throttle = -1.0
		elif _player_racer.touch_auto_gas and absf(throttle) < 0.05:
			throttle = 1.0

	_input_accum += delta
	var changed := absf(throttle - _last_sent_throttle) > 0.05 or absf(steer - _last_sent_steer) > 0.05
	if changed or _input_accum >= INPUT_SEND_INTERVAL:
		_input_accum = 0.0
		_last_sent_throttle = throttle
		_last_sent_steer = steer
		_rpc_submit_input.rpc_id(1, throttle, steer)


func _send_host_snapshot() -> void:
	var count := _racers.size()
	var needed := count * RacerScript.NET_STATE_BYTES
	if _snapshot_buf.size() != needed:
		_snapshot_buf.resize(needed)
	for i in range(count):
		_racers[i].encode_net_state(_snapshot_buf, i * RacerScript.NET_STATE_BYTES)
	_rpc_sync_snapshot.rpc(_race_time, _race_running, _countdown_timer, _snapshot_buf)


@rpc("authority", "call_local", "reliable")
func _rpc_start_race() -> void:
	_waiting_for_players = false
	_start_race()


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_snapshot(host_time: float, host_running: bool, host_countdown: float, states_buf: PackedByteArray) -> void:
	_race_time = host_time
	_countdown_timer = host_countdown
	if _waiting_for_players:
		_waiting_for_players = false
	if host_running and not _race_running:
		_start_race()
	var count := mini(_racers.size(), states_buf.size() / RacerScript.NET_STATE_BYTES)
	for i in range(count):
		_racers[i].decode_net_state(states_buf, i * RacerScript.NET_STATE_BYTES)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_submit_input(throttle: float, steer: float) -> void:
	if not NetworkManager.is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	for r in _racers:
		if r.peer_id == sender:
			r.remote_throttle = clampf(throttle, -1.0, 1.0)
			r.remote_steer = clampf(steer, -1.0, 1.0)
			return


@rpc("any_peer", "call_remote", "reliable")
func _rpc_trigger_action(action_name: String) -> void:
	if not NetworkManager.is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	for r in _racers:
		if r.peer_id == sender:
			_execute_racer_action(r, action_name)
			return


@rpc("authority", "call_remote", "reliable")
func _rpc_spawn_projectile(shooter_idx: int, spawn_pos: Vector3, dir: Vector3, is_homing: bool, locked_idx: int) -> void:
	if _projectiles_root == null:
		return
	var proj := ProjectileScript.new()
	proj.is_visual_only = true
	if shooter_idx >= 0 and shooter_idx < _racers.size():
		proj.shooter = _racers[shooter_idx]
	proj.is_homing = is_homing
	proj.direction = dir
	proj.racers_ref = _racers
	if locked_idx >= 0 and locked_idx < _racers.size():
		proj.set_locked_target(_racers[locked_idx])
	_projectiles_root.add_child(proj)
	proj.global_position = spawn_pos


@rpc("authority", "call_remote", "reliable")
func _rpc_bubble_collected(bubble_idx: int) -> void:
	if bubble_idx >= 0 and bubble_idx < _bubbles.size():
		_bubbles[bubble_idx].force_collect_visual()


@rpc("authority", "call_remote", "reliable")
func _rpc_show_banner(text: String, color: Color) -> void:
	if hud:
		hud.show_event_banner(text, color)


@rpc("authority", "call_remote", "reliable")
func _rpc_snap_camera() -> void:
	_snap_camera_to_player()


@rpc("authority", "call_remote", "reliable")
func _rpc_show_finish(place: int, f_time: float) -> void:
	if _local_finish_shown or hud == null:
		return
	_local_finish_shown = true
	hud.show_finish_screen(place, f_time, _racers, false)


func _on_bubble_collected(bubble_idx: int) -> void:
	if NetworkManager.is_multiplayer and NetworkManager.is_host():
		_rpc_bubble_collected.rpc(bubble_idx)


func _on_racer_projectile_spawned(shooter: Racer, spawn_pos: Vector3, dir: Vector3, is_homing: bool, locked_target: Racer) -> void:
	if not NetworkManager.is_multiplayer or not NetworkManager.is_host():
		return
	var locked_idx: int = locked_target.racer_index if locked_target != null else -1
	_rpc_spawn_projectile.rpc(shooter.racer_index, spawn_pos, dir, is_homing, locked_idx)


func _send_banner_to_racer(racer, text: String, color: Color) -> void:
	if racer == _player_racer:
		if hud:
			hud.show_event_banner(text, color)
	elif NetworkManager.is_multiplayer and NetworkManager.is_host() and racer.peer_id > 1:
		_rpc_show_banner.rpc_id(racer.peer_id, text, color)


func _start_race() -> void:
	_race_running = true
	for r in _racers:
		r.race_started = true
	if hud:
		hud.hide_countdown()
		hud.show_event_banner("Los geht's!", Color(0.32, 0.96, 0.50))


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
	if _player_racer.double_speed_timer > 0.0:
		boost_pull = 1.8
		target_fov = 83.0
	elif _player_racer.nitro_timer > 0.0 or _player_racer.unstoppable_timer > 0.0:
		boost_pull = 1.1
		target_fov = 76.0

	var desired_pos: Vector3 = _player_racer.global_position + back * (9.4 + boost_pull) + Vector3(0, 4.7, 0)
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


# --- Global Special Powers Handler ---

func _on_racer_special_triggered(caster, special_id: String) -> void:
	_update_placements()

	match special_id:
		"swap_place":
			_execute_place_swap(caster)
		"mini_rivals":
			for r in _racers:
				if r != caster and not r.finished:
					r.apply_mini_curse(10.0)
			_send_banner_to_racer(caster, "Mini-Quak!", Color(1.0, 0.85, 0.2))
		"shockwave":
			for r in _racers:
				if r == caster or r.finished:
					continue
				if caster.global_position.distance_to(r.global_position) <= 28.0:
					r.trigger_stun("Plattsch!", "shockwave")
			_send_banner_to_racer(caster, "Quak-Welle!", Color(1.0, 0.78, 0.18))
		"bubble_barrage":
			_execute_bubble_barrage(caster)


func _execute_bubble_barrage(caster) -> void:
	var targets: Array = []
	if caster.placement <= 1:
		# Already 1st place: target the 3 opponents directly behind (places 2, 3, 4)
		for place in [2, 3, 4]:
			for r in _racers:
				if r != caster and not r.finished and r.placement == place:
					targets.append(r)
					break
	else:
		# Target every opponent currently ahead of the caster
		for r in _racers:
			if r != caster and not r.finished and r.placement < caster.placement:
				targets.append(r)

	for t in targets:
		caster.fire_targeted_homing_shot(t)

	_send_banner_to_racer(caster, "Seifen-Salve!", Color(1.0, 0.45, 0.82))


func _execute_place_swap(caster) -> void:
	if caster.placement <= 1:
		caster.nitro_timer = maxf(caster.nitro_timer, 5.0)
		_send_banner_to_racer(caster, "Spitzen-Turbo!", Color(1.0, 0.88, 0.2))
		return

	# Check if ANY duck is already in the final lap (or finished)
	var anyone_on_last_lap := false
	for r in _racers:
		if r.finished or r.current_lap >= GameData.TOTAL_LAPS:
			anyone_on_last_lap = true
			break

	var target_place: int = (caster.placement - 1) if anyone_on_last_lap else 1
	var target = null
	for r in _racers:
		if r.placement == target_place and not r.finished:
			target = r
			break

	if target == null or target == caster:
		caster.nitro_timer = maxf(caster.nitro_timer, 5.0)
		return

	# Swap positions, rotations, and lap/progress state
	var tmp_pos: Vector3 = caster.global_position
	var tmp_rot: Vector3 = caster.rotation
	var tmp_lap: int = caster.current_lap
	var tmp_prog: float = caster.track_progress
	var tmp_prev: float = caster._prev_track_t
	var tmp_half: bool = caster._passed_halfway
	var tmp_tot: float = caster.total_progress

	caster.global_position = target.global_position
	caster.rotation = target.rotation
	caster.current_lap = target.current_lap
	caster.track_progress = target.track_progress
	caster._prev_track_t = target._prev_track_t
	caster._passed_halfway = target._passed_halfway
	caster.total_progress = target.total_progress

	target.global_position = tmp_pos
	target.rotation = tmp_rot
	target.current_lap = tmp_lap
	target.track_progress = tmp_prog
	target._prev_track_t = tmp_prev
	target._passed_halfway = tmp_half
	target.total_progress = tmp_tot

	_update_placements()

	_send_banner_to_racer(caster, "Platz-Tausch!", Color(1.0, 0.86, 0.18))
	_send_banner_to_racer(target, "Getauscht!", Color(1.0, 0.40, 0.40))
	if caster == _player_racer or target == _player_racer:
		_snap_camera_to_player()
	if NetworkManager.is_multiplayer and NetworkManager.is_host():
		if caster.peer_id > 1:
			_rpc_snap_camera.rpc_id(caster.peer_id)
		if target.peer_id > 1:
			_rpc_snap_camera.rpc_id(target.peer_id)


func _on_racer_lap_changed(racer, new_lap: int) -> void:
	if new_lap == GameData.TOTAL_LAPS:
		_send_banner_to_racer(racer, "Letzte Runde!", Color(1.0, 0.84, 0.16))
	else:
		_send_banner_to_racer(racer, "Runde %d" % new_lap, Color(0.45, 0.92, 1.0))


func _on_racer_finished(racer) -> void:
	racer.finish_time = _race_time
	_update_placements()
	if racer == _player_racer and hud and not _local_finish_shown:
		_local_finish_shown = true
		hud.show_finish_screen(_player_racer.placement, _race_time, _racers, NetworkManager.is_host())
	elif NetworkManager.is_multiplayer and NetworkManager.is_host() and racer.peer_id > 1:
		_rpc_show_finish.rpc_id(racer.peer_id, racer.placement, _race_time)


func _on_racer_status_event(racer, message: String) -> void:
	var col := Color(1.0, 0.88, 0.2)
	if message in ["Autsch!", "Plattsch!", "Mini-Quak!", "Getauscht!", "Heiß!!", "Nessie!", "Verbrannt!", "Strudel!"]:
		col = Color(1.0, 0.36, 0.36)
	elif message in ["Turbo!", "Juhu!", "Wasserfall!"]:
		col = Color(0.28, 0.94, 1.0)
	_send_banner_to_racer(racer, message, col)


func _toggle_pause() -> void:
	if _player_racer != null and _player_racer.finished:
		return
	_paused = not _paused
	if not NetworkManager.is_multiplayer:
		get_tree().paused = _paused
	if hud:
		hud.set_paused(_paused, NetworkManager.is_host())


func _on_resume_requested() -> void:
	_paused = false
	get_tree().paused = false
	if hud:
		hud.set_paused(false, NetworkManager.is_host())


func _on_restart_requested() -> void:
	get_tree().paused = false
	if NetworkManager.is_multiplayer:
		if NetworkManager.is_host():
			NetworkManager.start_multiplayer_race()
	else:
		get_tree().reload_current_scene()


func _on_menu_requested() -> void:
	get_tree().paused = false
	if NetworkManager.is_multiplayer:
		NetworkManager.leave_room()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _on_host_disconnected() -> void:
	get_tree().paused = false
	if hud:
		hud.show_event_banner("Verbindung zum Host verloren!", Color(1.0, 0.36, 0.36))
	await get_tree().create_timer(1.8).timeout
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _on_player_left_mid_race(left_peer_id: int, p_name: String) -> void:
	for r in _racers:
		if r.peer_id == left_peer_id:
			r.peer_id = 0
			r.is_human = false
			break
	if hud:
		hud.show_event_banner("%s hat verlassen (KI übernimmt)" % p_name, Color(1.0, 0.78, 0.32))


func _on_rematch_starting(_config: Dictionary) -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _exit_tree() -> void:
	if NetworkManager.host_disconnected.is_connected(_on_host_disconnected):
		NetworkManager.host_disconnected.disconnect(_on_host_disconnected)
	if NetworkManager.player_left_mid_race.is_connected(_on_player_left_mid_race):
		NetworkManager.player_left_mid_race.disconnect(_on_player_left_mid_race)
	if NetworkManager.race_starting.is_connected(_on_rematch_starting):
		NetworkManager.race_starting.disconnect(_on_rematch_starting)
	if NetworkManager.all_players_loaded.is_connected(_on_all_players_loaded):
		NetworkManager.all_players_loaded.disconnect(_on_all_players_loaded)
