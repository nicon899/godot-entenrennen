class_name Racer
extends CharacterBody3D

signal lap_changed(racer: Racer, new_lap: int)
signal finished_race(racer: Racer)
signal status_event(racer: Racer, message: String)
signal special_triggered(racer: Racer, special_id: String)
signal projectile_spawned(shooter: Racer, spawn_pos: Vector3, direction: Vector3, is_homing: bool, locked_target: Racer)

const VisualBuilder = preload("res://scripts/visuals/racer_visual_builder.gd")
const ProjectileScript = preload("res://scripts/gameplay/projectile.gd")

const NITRO_DURATION: float = 1.0
const NITRO_SPEED_MULT: float = 2.0
const POST_STUN_INVULN: float = 1.6
const SHOOT_COOLDOWN: float = 0.45
const GRAVITY: float = 30.0
const FAST_SURFACE_MULT: float = 1.38
const SLOW_SURFACE_MULT: float = 0.65

var is_player: bool = false # True only for the locally controlled player (camera + HUD)
var is_human: bool = false # True for any human player (local or remote)
var peer_id: int = 0 # 0 = AI, 1 = host, >1 = remote client
var racer_index: int = 0
var is_network_puppet: bool = false # True on clients (host is authoritative for physics & collisions)
var show_nametag: bool = false

var remote_throttle: float = 0.0
var remote_steer: float = 0.0
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_rot_y: float = 0.0
var _net_target_speed: float = 0.0
var _net_since_snapshot: float = 0.0
var _net_has_snapshot: bool = false
var _net_steer: float = 0.0
var _bump_cooldown: float = 0.0

const NET_STATE_BYTES: int = 32

var racer_name: String = "Ente"
var duck_data = null
var boat_data = null
var track_data = null
var ai_config: Dictionary = {}

# Track references set by RaceManager
var track_curve: Curve3D = null
var track_length: float = 1.0
var track_width: float = 20.0
var all_racers: Array = []
var all_obstacles: Array = []
var all_bubbles: Array = []
var projectiles_parent: Node3D = null
var _cached_track_offset: float = 0.0
var _cached_offset_valid: bool = false

# Race state
var race_started: bool = false
var finished: bool = false
var finish_time: float = 0.0
var current_lap: int = 1
var placement: int = 1
var track_progress: float = 0.0 # 0..1 on current lap
var total_progress: float = 0.0 # (current_lap - 1) + track_progress
var _prev_track_t: float = 0.0
var _passed_halfway: bool = false

# Energy & Abilities
var energy: float = 0.0
var nitro_timer: float = 0.0
var double_speed_timer: float = 0.0
var unstoppable_timer: float = 0.0
var magnet_timer: float = 0.0
var shield_timer: float = 0.0
var mini_timer: float = 0.0
var stun_timer: float = 0.0
var invuln_timer: float = 0.0
var _shoot_cooldown: float = 0.0

# Surface zones & Jumping
var _fast_zone_count: int = 0
var _slow_zone_count: int = 0
var water_base_y: float = 0.0
var height_y: float = 0.0
var vertical_vel: float = 0.0
var _waterfall_banner_cd: float = 0.0

# Physics & visuals
var current_speed: float = 0.0
var _visual_root: Node3D
var _duck_root: Node3D
var _body_pivot: Node3D
var _head_pivot: Node3D
var _beak_lower: Node3D
var _wing_left: Node3D
var _wing_right: Node3D
var _tail_pivot: Node3D
var _eyes_pivot: Node3D
var _steering_wheel: Node3D
var _propeller: Node3D
var _wake_root: Node3D
var _nitro_flame: Node3D
var _special_aura: Node3D
var _shield_bubble: Node3D
var _dizzy_stars: Node3D
var _bob_time: float = 0.0
var _steer_visual: float = 0.0
var _quack_timer: float = 0.0
var _happy_hop_timer: float = 0.0
var _shoot_recoil: float = 0.0
var _squash_amount: float = 0.0
var _blink_timer: float = 2.0
var _was_airborne: bool = false
var _obstacle_alert: float = 0.0
var _obstacle_look_dir: float = 0.0
var _obstacle_scan_timer: float = 0.0

# Touch / Mobile input state (driven by TouchControls when active)
var touch_active: bool = false
var touch_auto_gas: bool = true
var touch_steer: float = 0.0
var touch_brake: bool = false

# AI state
var _ai_lane_offset: float = 0.0
var _ai_lane_timer: float = 0.0
var _ai_split_side: float = 1.0
var _ai_skill: float = 0.92


func setup(p_is_player: bool, p_duck, p_boat, p_track_data, p_curve: Curve3D, p_proj_parent: Node3D, p_ai_config: Dictionary, p_custom_name: String = "", p_peer_id: int = 0, p_racer_index: int = 0, p_is_puppet: bool = false, p_show_nametag: bool = false) -> void:
	is_player = p_is_player
	peer_id = p_peer_id
	is_human = p_is_player or (p_peer_id > 0)
	racer_index = p_racer_index
	is_network_puppet = p_is_puppet
	show_nametag = p_show_nametag
	duck_data = p_duck
	boat_data = p_boat
	track_data = p_track_data
	ai_config = p_ai_config
	racer_name = p_custom_name if not p_custom_name.is_empty() else p_duck.display_name
	track_curve = p_curve
	track_length = maxf(1.0, p_curve.get_baked_length())
	track_width = p_track_data.track_width
	projectiles_parent = p_proj_parent
	_ai_lane_offset = randf_range(-0.48, 0.48)
	_ai_split_side = -1.0 if randf() < 0.5 else 1.0
	var s_min := float(ai_config.get("speed_min", 0.88))
	var s_max := float(ai_config.get("speed_max", 0.98))
	_ai_skill = randf_range(s_min, s_max)


func _ready() -> void:
	if is_network_puppet:
		collision_layer = 0
		collision_mask = 0
	else:
		collision_layer = 1
		collision_mask = 1
		var col := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		shape.radius = 0.95
		shape.height = 2.6
		col.shape = shape
		col.rotation_degrees = Vector3(90, 0, 0)
		col.position = Vector3(0, 0.55, 0)
		add_child(col)

	if duck_data != null and boat_data != null:
		var parts := VisualBuilder.build_racer_visual(duck_data, boat_data)
		_visual_root = parts["root"]
		_duck_root = parts["duck_root"]
		_body_pivot = parts["body_pivot"]
		_head_pivot = parts["head_pivot"]
		_beak_lower = parts["beak_lower"]
		_wing_left = parts["wing_left"]
		_wing_right = parts["wing_right"]
		_tail_pivot = parts["tail_pivot"]
		_eyes_pivot = parts["eyes_pivot"]
		_steering_wheel = parts["steering_wheel"]
		_propeller = parts["propeller"]
		_wake_root = parts["wake_root"]
		_nitro_flame = parts["nitro_flame"]
		_special_aura = parts["special_aura"]
		_shield_bubble = parts["shield_bubble"]
		_dizzy_stars = parts["dizzy_stars"]
		add_child(_visual_root)

	if show_nametag:
		var tag := Label3D.new()
		tag.text = racer_name
		tag.position = Vector3(0, 2.75, 0)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = false
		tag.font_size = 42
		tag.outline_size = 10
		tag.modulate = Color(1.0, 0.94, 0.45)
		tag.outline_modulate = Color(0.08, 0.17, 0.30)
		tag.pixel_size = 0.0085
		add_child(tag)

	_bob_time = randf() * TAU


func _physics_process(delta: float) -> void:
	_bob_time += delta
	_cached_offset_valid = false
	if _bump_cooldown > 0.0:
		_bump_cooldown = maxf(0.0, _bump_cooldown - delta)
	if _waterfall_banner_cd > 0.0:
		_waterfall_banner_cd = maxf(0.0, _waterfall_banner_cd - delta)

	if is_network_puppet:
		_update_puppet(delta)
		return

	_update_timers(delta)

	if not race_started:
		_update_visual_animation(delta, 0.0)
		return

	if stun_timer > 0.0:
		current_speed = move_toward(current_speed, 0.0, 42.0 * delta)
		velocity = Vector3.ZERO
		_update_jump_physics(delta)
		_update_stun_ruckel_animation(delta)
		_update_track_progress()
		return

	var throttle: float = 0.0
	var steer: float = 0.0

	if is_player and not finished:
		throttle = Input.get_axis("brake", "accelerate")
		steer = Input.get_axis("steer_right", "steer_left")
		if touch_active:
			if absf(touch_steer) > 0.02:
				steer = clampf(touch_steer, -1.0, 1.0)
			if touch_brake:
				throttle = -1.0
			elif touch_auto_gas and absf(throttle) < 0.05:
				throttle = 1.0
		_handle_player_abilities()
	elif is_human and not finished:
		throttle = clampf(remote_throttle, -1.0, 1.0)
		steer = clampf(remote_steer, -1.0, 1.0)
	else:
		var ai_ctrl := _compute_ai_controls(delta)
		throttle = ai_ctrl.x
		steer = ai_ctrl.y
		if not finished:
			_handle_ai_abilities()

	_apply_boat_physics(delta, throttle, steer)
	_update_jump_physics(delta)
	_keep_within_track_bounds(delta)
	_update_magnet_and_shield(delta)
	_update_track_progress()
	_update_visual_animation(delta, steer)


func _update_timers(delta: float) -> void:
	if nitro_timer > 0.0:
		nitro_timer = maxf(0.0, nitro_timer - delta)
	if double_speed_timer > 0.0:
		double_speed_timer = maxf(0.0, double_speed_timer - delta)
	if unstoppable_timer > 0.0:
		unstoppable_timer = maxf(0.0, unstoppable_timer - delta)
	if magnet_timer > 0.0:
		magnet_timer = maxf(0.0, magnet_timer - delta)
	if shield_timer > 0.0:
		shield_timer = maxf(0.0, shield_timer - delta)
	if mini_timer > 0.0:
		mini_timer = maxf(0.0, mini_timer - delta)
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)
		if stun_timer == 0.0:
			invuln_timer = POST_STUN_INVULN
			if _visual_root:
				_visual_root.position = Vector3.ZERO
				_visual_root.rotation = Vector3.ZERO
			if _duck_root:
				_duck_root.rotation = Vector3.ZERO
	if invuln_timer > 0.0:
		invuln_timer = maxf(0.0, invuln_timer - delta)
	if _shoot_cooldown > 0.0:
		_shoot_cooldown = maxf(0.0, _shoot_cooldown - delta)
	if _quack_timer > 0.0:
		_quack_timer = maxf(0.0, _quack_timer - delta)
	if _happy_hop_timer > 0.0:
		_happy_hop_timer = maxf(0.0, _happy_hop_timer - delta)
	if _shoot_recoil > 0.0:
		_shoot_recoil = maxf(0.0, _shoot_recoil - delta * 4.5)
	_squash_amount = lerpf(_squash_amount, 0.0, minf(1.0, delta * 9.0))
	_blink_timer -= delta
	if _blink_timer <= -0.12:
		_blink_timer = randf_range(2.2, 4.6)
	_update_obstacle_awareness(delta)


func _update_obstacle_awareness(delta: float) -> void:
	if not is_player:
		return
	_obstacle_scan_timer -= delta
	if _obstacle_scan_timer > 0.0:
		return
	_obstacle_scan_timer = 0.15

	var found_alert := 0.0
	var look_dir := 0.0
	if race_started and stun_timer <= 0.0 and unstoppable_timer <= 0.0:
		var forward := -global_transform.basis.z
		forward.y = 0.0
		forward = forward.normalized()
		var obs_list := all_obstacles if not all_obstacles.is_empty() else get_tree().get_nodes_in_group("obstacles")
		for obs in obs_list:
			if not is_instance_valid(obs):
				continue
			var d_vec: Vector3 = obs.global_position - global_position
			d_vec.y = 0.0
			var dist_sq := d_vec.length_squared()
			if dist_sq > 1.0 and dist_sq < 324.0:
				var dist := sqrt(dist_sq)
				var dir_n := d_vec / dist
				if forward.dot(dir_n) > 0.72:
					var strength := clampf(1.0 - (dist / 18.0), 0.2, 1.0)
					if strength > found_alert:
						found_alert = strength
						look_dir = clampf(forward.signed_angle_to(dir_n, Vector3.UP), -0.6, 0.6)
	_obstacle_alert = lerpf(_obstacle_alert, found_alert, 0.45)
	_obstacle_look_dir = lerpf(_obstacle_look_dir, look_dir, 0.45)


func _handle_player_abilities() -> void:
	if Input.is_action_just_pressed("special"):
		activate_special()
	if Input.is_action_just_pressed("nitro"):
		activate_nitro()
	if Input.is_action_just_pressed("shoot_homing"):
		fire_homing_shot()
	if Input.is_action_just_pressed("shoot_simple"):
		fire_simple_shot()


func _apply_boat_physics(delta: float, throttle: float, steer: float) -> void:
	var base_max: float = boat_data.max_speed
	var base_accel: float = boat_data.acceleration
	var base_handling: float = boat_data.handling

	if not is_human:
		base_max *= _ai_skill

	# Speed multipliers from abilities, mini curse, and water surface
	var speed_mult: float = 1.0
	if double_speed_timer > 0.0:
		speed_mult *= 2.0
	if nitro_timer > 0.0:
		speed_mult *= NITRO_SPEED_MULT
	if magnet_timer > 0.0:
		speed_mult *= 1.25
	if mini_timer > 0.0:
		speed_mult *= 0.60

	# Water surface speed effect (only when on water, not airborne)
	if height_y <= 0.4:
		if _fast_zone_count > 0:
			speed_mult *= FAST_SURFACE_MULT
		elif _slow_zone_count > 0 and unstoppable_timer <= 0.0:
			speed_mult *= SLOW_SURFACE_MULT

	var effective_max: float = base_max * speed_mult
	var is_boosting := (nitro_timer > 0.0 or double_speed_timer > 0.0)
	var effective_accel: float = base_accel * (1.7 if is_boosting else 1.0)

	if is_boosting:
		throttle = maxf(throttle, 1.0)

	if throttle > 0.05:
		current_speed = move_toward(current_speed, effective_max * throttle, effective_accel * delta)
	elif throttle < -0.05:
		current_speed = move_toward(current_speed, -base_max * 0.35, effective_accel * 1.4 * delta)
	else:
		current_speed = move_toward(current_speed, 0.0, base_accel * 0.55 * delta)

	# Steering (reduced slightly in mid-air)
	var air_steer := 0.55 if height_y > 0.25 else 1.0
	var turn_factor := clampf(absf(current_speed) / 8.0, 0.35, 1.0)
	var reverse_sign := -1.0 if current_speed < -0.5 else 1.0
	rotate_y(steer * base_handling * turn_factor * reverse_sign * air_steer * delta)

	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()

	velocity = forward * current_speed
	velocity.y = 0.0
	move_and_slide()
	_handle_boat_bump_collisions()
	global_position.y = water_base_y + height_y


func _handle_boat_bump_collisions() -> void:
	if _bump_cooldown > 0.0:
		return
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var other := col.get_collider()
		if other is Racer and other != self:
			var push: Vector3 = global_position - other.global_position
			push.y = 0.0
			if push.length_squared() < 0.001:
				push = Vector3(1, 0, 0)
			else:
				push = push.normalized()
			global_position += push * 0.32
			other.global_position -= push * 0.32
			_squash_amount = maxf(_squash_amount, 0.16)
			_quack_timer = maxf(_quack_timer, 0.20)
			other._squash_amount = maxf(other._squash_amount, 0.16)
			other._quack_timer = maxf(other._quack_timer, 0.20)
			_bump_cooldown = 0.18
			other._bump_cooldown = 0.18
			break


func encode_net_state(buf: PackedByteArray, offset: int) -> void:
	var flags: int = 0
	if nitro_timer > 0.0: flags |= 1
	if double_speed_timer > 0.0: flags |= 2
	if unstoppable_timer > 0.0: flags |= 4
	if magnet_timer > 0.0: flags |= 8
	if shield_timer > 0.0: flags |= 16
	if mini_timer > 0.0: flags |= 32
	if stun_timer > 0.0: flags |= 64
	if invuln_timer > 0.0: flags |= 128
	if _fast_zone_count > 0: flags |= 256
	if _slow_zone_count > 0: flags |= 512
	if finished: flags |= 1024

	buf.encode_float(offset + 0, global_position.x)
	buf.encode_float(offset + 4, global_position.z)
	buf.encode_float(offset + 8, global_position.y)
	buf.encode_float(offset + 12, rotation.y)
	buf.encode_float(offset + 16, current_speed)
	buf.encode_s16(offset + 20, clampi(int(round(vertical_vel * 100.0)), -32000, 32000))
	buf.encode_u16(offset + 22, flags)
	buf.encode_u8(offset + 24, clampi(int(round(energy)), 0, 255))
	buf.encode_u8(offset + 25, (clampi(current_lap, 0, 15) << 4) | clampi(placement, 0, 15))
	buf.encode_s8(offset + 26, clampi(int(round(_steer_visual * 100.0)), -127, 127))
	buf.encode_u8(offset + 27, 0)
	buf.encode_float(offset + 28, finish_time)


func decode_net_state(buf: PackedByteArray, offset: int) -> void:
	if offset + NET_STATE_BYTES > buf.size():
		return
	var tx := buf.decode_float(offset + 0)
	var tz := buf.decode_float(offset + 4)
	var ty := buf.decode_float(offset + 8)
	var new_pos := Vector3(tx, ty, tz)
	var new_rot_y := buf.decode_float(offset + 12)
	var new_speed := buf.decode_float(offset + 16)
	var new_vvel := float(buf.decode_s16(offset + 20)) * 0.01
	var flags := buf.decode_u16(offset + 22)
	var new_energy := float(buf.decode_u8(offset + 24))
	var lap_place := buf.decode_u8(offset + 25)
	var new_lap := (lap_place >> 4) & 15
	var new_place := lap_place & 15
	var new_steer := float(buf.decode_s8(offset + 26)) * 0.01
	var new_finish_time := buf.decode_float(offset + 28)

	var dist := global_position.distance_to(new_pos)
	if not _net_has_snapshot or dist > 12.0:
		global_position = new_pos
		rotation.y = new_rot_y
		current_speed = new_speed

	_net_target_pos = new_pos
	_net_target_rot_y = new_rot_y
	_net_target_speed = new_speed
	_net_since_snapshot = 0.0
	_net_has_snapshot = true

	if not is_player:
		current_speed = new_speed
		vertical_vel = new_vvel
	else:
		vertical_vel = lerpf(vertical_vel, new_vvel, 0.5)

	if track_data != null and track_data.has_elevation and track_curve != null:
		var off := track_curve.get_closest_offset(Vector3(tx, 0.0, tz))
		var t_val := clampf(off / track_length, 0.0, 1.0)
		water_base_y = track_data.sample_elevation(t_val)
		height_y = maxf(0.0, ty - water_base_y)
	else:
		water_base_y = 0.0
		height_y = maxf(0.0, ty)

	energy = new_energy
	current_lap = new_lap
	placement = new_place
	_net_steer = new_steer

	nitro_timer = 0.25 if (flags & 1) != 0 else 0.0
	double_speed_timer = 0.25 if (flags & 2) != 0 else 0.0
	unstoppable_timer = 0.25 if (flags & 4) != 0 else 0.0
	magnet_timer = 0.25 if (flags & 8) != 0 else 0.0
	shield_timer = 0.25 if (flags & 16) != 0 else 0.0
	mini_timer = 0.25 if (flags & 32) != 0 else 0.0
	var was_stunned := stun_timer > 0.0
	stun_timer = 0.25 if (flags & 64) != 0 else 0.0
	if was_stunned and stun_timer == 0.0:
		if _visual_root:
			_visual_root.position = Vector3.ZERO
			_visual_root.rotation = Vector3.ZERO
		if _duck_root:
			_duck_root.rotation = Vector3.ZERO
	invuln_timer = 0.25 if (flags & 128) != 0 else 0.0
	_fast_zone_count = 1 if (flags & 256) != 0 else 0
	_slow_zone_count = 1 if (flags & 512) != 0 else 0
	finished = (flags & 1024) != 0
	finish_time = new_finish_time


func _update_puppet(delta: float) -> void:
	_blink_timer -= delta
	if _blink_timer <= -0.12:
		_blink_timer = randf_range(2.2, 4.6)
	_squash_amount = lerpf(_squash_amount, 0.0, minf(1.0, delta * 9.0))
	if _quack_timer > 0.0:
		_quack_timer = maxf(0.0, _quack_timer - delta)
	if _happy_hop_timer > 0.0:
		_happy_hop_timer = maxf(0.0, _happy_hop_timer - delta)
	if _shoot_recoil > 0.0:
		_shoot_recoil = maxf(0.0, _shoot_recoil - delta * 4.5)

	_net_since_snapshot += delta

	# Local client-side prediction for our own boat so steering & gas feel instant!
	if is_player and race_started and not finished and stun_timer <= 0.0:
		var throttle := Input.get_axis("brake", "accelerate")
		var steer := Input.get_axis("steer_right", "steer_left")
		if touch_active:
			if absf(touch_steer) > 0.02:
				steer = clampf(touch_steer, -1.0, 1.0)
			if touch_brake:
				throttle = -1.0
			elif touch_auto_gas and absf(throttle) < 0.05:
				throttle = 1.0

		var base_max: float = boat_data.max_speed
		var base_accel: float = boat_data.acceleration
		var base_handling: float = boat_data.handling
		var speed_mult := 1.0
		if double_speed_timer > 0.0:
			speed_mult *= 2.0
		if nitro_timer > 0.0:
			speed_mult *= NITRO_SPEED_MULT
		if magnet_timer > 0.0:
			speed_mult *= 1.25
		if mini_timer > 0.0:
			speed_mult *= 0.60
		if height_y <= 0.4:
			if _fast_zone_count > 0:
				speed_mult *= FAST_SURFACE_MULT
			elif _slow_zone_count > 0 and unstoppable_timer <= 0.0:
				speed_mult *= SLOW_SURFACE_MULT

		var effective_max := base_max * speed_mult
		var is_boosting := (nitro_timer > 0.0 or double_speed_timer > 0.0)
		var effective_accel := base_accel * (1.7 if is_boosting else 1.0)
		if is_boosting:
			throttle = maxf(throttle, 1.0)

		if throttle > 0.05:
			current_speed = move_toward(current_speed, effective_max * throttle, effective_accel * delta)
		elif throttle < -0.05:
			current_speed = move_toward(current_speed, -base_max * 0.35, effective_accel * 1.4 * delta)
		else:
			current_speed = move_toward(current_speed, 0.0, base_accel * 0.55 * delta)

		var air_steer := 0.55 if height_y > 0.25 else 1.0
		var turn_factor := clampf(absf(current_speed) / 8.0, 0.35, 1.0)
		var reverse_sign := -1.0 if current_speed < -0.5 else 1.0
		rotate_y(steer * base_handling * turn_factor * reverse_sign * air_steer * delta)

		var forward := -global_transform.basis.z
		forward.y = 0.0
		forward = forward.normalized()
		global_position += forward * current_speed * delta
		_keep_within_track_bounds(delta)

		# Smoothly reconcile toward host authoritative state without snapping
		if _net_has_snapshot:
			var host_fwd := Vector3(-sin(_net_target_rot_y), 0.0, -cos(_net_target_rot_y))
			var extrap_t := minf(_net_since_snapshot, 0.14)
			var host_est := _net_target_pos + host_fwd * (_net_target_speed * extrap_t)
			var err_xz := Vector2(host_est.x - global_position.x, host_est.z - global_position.z).length()
			var corr_rate := 10.0 if err_xz > 3.0 else 5.5
			var w := 1.0 - exp(-corr_rate * delta)
			global_position.x = lerpf(global_position.x, host_est.x, w)
			global_position.z = lerpf(global_position.z, host_est.z, w)
			global_position.y = lerpf(global_position.y, _net_target_pos.y, 1.0 - exp(-14.0 * delta))
			rotation.y = lerp_angle(rotation.y, _net_target_rot_y, 1.0 - exp(-5.0 * delta))
			current_speed = lerpf(current_speed, _net_target_speed, 1.0 - exp(-6.0 * delta))

		_update_visual_animation(delta, steer)
		return

	# Remote puppets (or local player while stunned/finished/countdown): smooth dead-reckoning!
	if _net_has_snapshot:
		var host_fwd := Vector3(-sin(_net_target_rot_y), 0.0, -cos(_net_target_rot_y))
		var extrap_t := minf(_net_since_snapshot, 0.16)
		var est_pos := _net_target_pos + host_fwd * (_net_target_speed * extrap_t)
		var lerp_w := 1.0 - exp(-14.0 * delta)
		global_position = global_position.lerp(est_pos, lerp_w)
		rotation.y = lerp_angle(rotation.y, _net_target_rot_y, lerp_w)

	if stun_timer > 0.0:
		_update_stun_ruckel_animation(delta)
	else:
		_update_visual_animation(delta, _net_steer)


func _get_closest_track_offset() -> float:
	if track_curve == null:
		return 0.0
	if not _cached_offset_valid:
		_cached_track_offset = track_curve.get_closest_offset(Vector3(global_position.x, 0.0, global_position.z))
		_cached_offset_valid = true
	return _cached_track_offset


func _update_jump_physics(delta: float) -> void:
	if track_data != null and track_data.has_elevation and track_curve != null:
		var offset := _get_closest_track_offset()
		var t_val := clampf(offset / track_length, 0.0, 1.0)
		var target_y: float = track_data.sample_elevation(t_val)
		var cur_world_y := water_base_y + height_y

		if target_y < cur_world_y - 0.35:
			# Plunging over a sharp waterfall edge! Keep current world height & fall naturally under gravity
			water_base_y = target_y
			height_y = cur_world_y - water_base_y
			if height_y > 3.0 and _waterfall_banner_cd <= 0.0:
				_waterfall_banner_cd = 2.5
				_quack_timer = 0.65
				if is_human:
					emit_signal("status_event", self, "Wasserfall!")
		else:
			# Smoothly climbing uphill or cruising on a flat terrace
			water_base_y = target_y
			if cur_world_y <= water_base_y:
				height_y = 0.0
				vertical_vel = maxf(0.0, vertical_vel)
			else:
				height_y = cur_world_y - water_base_y

	if height_y > 0.0 or vertical_vel > 0.0:
		_was_airborne = true
		vertical_vel -= GRAVITY * delta
		height_y += vertical_vel * delta
		if height_y <= 0.0:
			var impact_speed := -vertical_vel
			height_y = 0.0
			vertical_vel = 0.0
			if _was_airborne:
				_was_airborne = false
				if impact_speed > 12.0:
					_squash_amount = -0.34 # Big waterfall splashdown!
					current_speed += 5.0
				else:
					_squash_amount = -0.26 # Juicy squash on splashdown!
	global_position.y = water_base_y + height_y


func _keep_within_track_bounds(delta: float) -> void:
	if track_curve == null:
		return
	var offset := _get_closest_track_offset()
	var t := clampf(offset / track_length, 0.0, 1.0)
	var center := track_curve.sample_baked(offset)
	var diff := Vector3(global_position.x - center.x, 0.0, global_position.z - center.z)

	var eff_half_w := get_effective_half_width(t)
	var max_dist := eff_half_w - 1.2
	if diff.length() > max_dist:
		var clamped := center + diff.normalized() * max_dist
		global_position.x = clamped.x
		global_position.z = clamped.z
		current_speed = move_toward(current_speed, current_speed * 0.88, 16.0 * delta)

	# Keep out of center divider island in split-path sections (unless jumping high over it)
	if track_data != null and height_y < 1.8:
		for split in track_data.split_sections:
			var ts := float(split["t_start"]) + 0.015
			var te := float(split["t_end"]) - 0.015
			if t >= ts and t <= te:
				var div_half := float(split.get("divider_width", 6.0)) * 0.5 + 0.9
				if diff.length() < div_half:
					var p_next := track_curve.sample_baked(fmod(offset + 2.0, track_length))
					var right := (p_next - center).normalized().cross(Vector3.UP).normalized()
					var side := 1.0 if diff.dot(right) >= 0.0 else -1.0
					var pushed := center + right * (side * div_half)
					global_position.x = pushed.x
					global_position.z = pushed.z


func get_effective_half_width(t: float) -> float:
	var half_w := track_width * 0.5
	if track_data == null:
		return half_w
	for split in track_data.split_sections:
		var ts := float(split["t_start"])
		var te := float(split["t_end"])
		if t >= ts and t <= te:
			var edge := minf((t - ts) / 0.025, (te - t) / 0.025)
			var blend := clampf(edge, 0.0, 1.0)
			half_w += float(split.get("extra_width", 14.0)) * 0.5 * blend
			break
	return half_w


func _update_magnet_and_shield(delta: float) -> void:
	# Blitz-Benni: Bubble Magnet pulls active soap bubbles within 22m
	if magnet_timer > 0.0:
		var bubbles_list := all_bubbles if not all_bubbles.is_empty() else get_tree().get_nodes_in_group("soap_bubbles")
		for node in bubbles_list:
			if not is_instance_valid(node) or not node.has_method("is_active") or not node.is_active():
				continue
			var d_sq := global_position.distance_squared_to(node.global_position)
			if d_sq < 484.0:
				if d_sq < 6.76:
					node.collect_by(self)
				else:
					var pull_dir: Vector3 = (global_position - node.global_position).normalized()
					node.global_position += pull_dir * 32.0 * delta

	# Panzer-Pia: Aqua Shield stuns any rival that bumps close
	if shield_timer > 0.0:
		for r in all_racers:
			if r == self or r == null or not is_instance_valid(r):
				continue
			if global_position.distance_to(r.global_position) < 3.2:
				r.trigger_stun("Schild-Rempler!", "shield")


func _update_track_progress() -> void:
	if track_curve == null:
		return
	var offset := _get_closest_track_offset()
	var new_t := clampf(offset / track_length, 0.0, 1.0)

	if new_t > 0.35 and new_t < 0.65:
		_passed_halfway = true

	if _prev_track_t > 0.78 and new_t < 0.22 and _passed_halfway:
		_passed_halfway = false
		if not finished:
			current_lap += 1
			if current_lap > GameData.TOTAL_LAPS:
				finished = true
				current_lap = GameData.TOTAL_LAPS
				emit_signal("finished_race", self)
			else:
				emit_signal("lap_changed", self, current_lap)

	_prev_track_t = new_t
	track_progress = new_t
	if finished:
		total_progress = float(GameData.TOTAL_LAPS) + 1.0
	else:
		total_progress = float(current_lap - 1) + track_progress


func _update_visual_animation(delta: float, steer: float) -> void:
	if _visual_root == null:
		return

	# Mini curse scaling
	var target_scale := Vector3.ONE * (0.52 if mini_timer > 0.0 else 1.0)
	_visual_root.scale = _visual_root.scale.lerp(target_scale, delta * 8.0)

	var speed_ratio := clampf(current_speed / maxf(1.0, boat_data.max_speed), 0.0, 2.2)
	var is_boosting := (nitro_timer > 0.0 or double_speed_timer > 0.0 or _fast_zone_count > 0)
	var is_slow_water := (_slow_zone_count > 0 and unstoppable_timer <= 0.0 and height_y <= 0.2)
	var is_airborne := height_y > 0.25

	# Gentle water bobbing (heavier chug in shallow water)
	var bob_amp := 0.11 if is_slow_water else 0.075
	var bob_freq := 7.5 if is_slow_water else (4.2 + speed_ratio * 2.5)
	var bob := sin(_bob_time * bob_freq) * bob_amp if not is_airborne else 0.0
	_visual_root.position = _visual_root.position.lerp(Vector3(0.0, bob, 0.0), delta * 10.0)

	_steer_visual = lerpf(_steer_visual, steer, delta * 8.5)
	var target_roll := _steer_visual * 0.28
	var target_pitch := clampf(vertical_vel * 0.036, -0.35, 0.44) if is_airborne else (speed_ratio * 0.09)

	_visual_root.rotation.z = lerpf(_visual_root.rotation.z, target_roll, delta * 10.0)
	_visual_root.rotation.x = lerpf(_visual_root.rotation.x, target_pitch, delta * 10.0)
	_visual_root.rotation.y = lerpf(_visual_root.rotation.y, 0.0, delta * 10.0)

	# Steering wheel & spinning propeller
	if _steering_wheel:
		_steering_wheel.rotation.z = lerpf(_steering_wheel.rotation.z, _steer_visual * 0.95, delta * 12.0)
	if _propeller:
		_propeller.rotate_z(delta * (4.0 + absf(current_speed) * 1.4))

	# Dynamic water wake foam
	if _wake_root:
		var show_wake := (not is_airborne and absf(current_speed) > 2.5)
		_wake_root.visible = show_wake
		if show_wake:
			var wake_len := clampf(speed_ratio * 1.15, 0.35, 2.2)
			var wake_w := 0.85 + sin(_bob_time * 18.0) * 0.08 + (0.25 if is_boosting else 0.0)
			_wake_root.scale = Vector3(wake_w, 1.0, wake_len)

	# Expressive, exaggerated Duck Animations (readable from chase camera!)
	var waiting_countdown := not race_started
	if _body_pivot:
		var body_lean_x := -0.32 if is_boosting else (-0.12 * speed_ratio)
		body_lean_x += _shoot_recoil * 0.45
		var body_lean_z := _steer_visual * 0.36
		var body_hop_y := absf(sin(_bob_time * (5.5 + speed_ratio * 3.5))) * (0.06 + speed_ratio * 0.05)

		if waiting_countdown:
			# Excited pre-race bouncing on the starting grid!
			body_hop_y = absf(sin(_bob_time * 7.5)) * 0.16
			body_lean_x = -0.10 + sin(_bob_time * 7.5) * 0.08
		elif finished:
			body_hop_y = absf(sin(_bob_time * 9.5)) * 0.28
		elif is_slow_water:
			body_lean_x = -0.22 + sin(_bob_time * 11.0) * 0.14
			body_hop_y = absf(sin(_bob_time * 11.0)) * 0.10
		elif _happy_hop_timer > 0.0:
			body_hop_y += sin(_happy_hop_timer * PI * 2.5) * 0.24

		_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, body_lean_x, delta * 10.0)
		_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, body_lean_z, delta * 10.0)
		_body_pivot.position.y = lerpf(_body_pivot.position.y, body_hop_y, delta * 14.0)

		# Squash & Stretch for lively cartoon feel!
		var s_y := 1.0 + _squash_amount
		if is_airborne:
			s_y += clampf(vertical_vel * 0.015, -0.10, 0.20)
		elif _obstacle_alert > 0.35:
			s_y -= 0.12 * _obstacle_alert # Flinch / duck down slightly!
		elif is_boosting:
			s_y += sin(_bob_time * 18.0) * 0.06
		var s_xz := 1.0 / sqrt(maxf(0.65, s_y))
		_body_pivot.scale = _body_pivot.scale.lerp(Vector3(s_xz, s_y, s_xz), delta * 14.0)

	if _head_pivot:
		var head_yaw := _steer_visual * 0.65
		var head_tilt := _steer_visual * 0.24
		var head_pitch := 0.28 if is_airborne else (-0.18 if is_boosting else sin(_bob_time * 6.0) * 0.08)

		if waiting_countdown:
			# Look around curiously at rival ducks before start!
			head_yaw = sin(_bob_time * 2.3) * 0.55
			head_tilt = cos(_bob_time * 2.3) * 0.16
		elif _obstacle_alert > 0.15:
			head_yaw = lerpf(head_yaw, _obstacle_look_dir * 1.3, _obstacle_alert)
			head_pitch = -0.10
		if _quack_timer > 0.0:
			head_pitch += sin(_quack_timer * 26.0) * 0.22

		_head_pivot.rotation.y = lerpf(_head_pivot.rotation.y, head_yaw, delta * 11.0)
		_head_pivot.rotation.x = lerpf(_head_pivot.rotation.x, head_pitch, delta * 11.0)
		_head_pivot.rotation.z = lerpf(_head_pivot.rotation.z, head_tilt, delta * 10.0)

	if _eyes_pivot:
		var blink_y := 0.08 if _blink_timer < 0.0 else 1.0
		_eyes_pivot.scale.y = lerpf(_eyes_pivot.scale.y, blink_y, delta * 28.0)

	if _beak_lower:
		var beak_open := 0.0
		if _quack_timer > 0.0:
			beak_open = 0.54 * absf(sin(_quack_timer * 18.0))
		elif is_airborne:
			beak_open = 0.42
		elif is_boosting:
			beak_open = 0.24 + absf(sin(_bob_time * 13.0)) * 0.20
		elif _obstacle_alert > 0.4:
			beak_open = 0.30 * _obstacle_alert
		_beak_lower.rotation.x = lerpf(_beak_lower.rotation.x, -beak_open, delta * 18.0)

	if _wing_left and _wing_right:
		var flap_l := 0.0
		var flap_r := 0.0
		var sweep := 0.0

		if is_airborne:
			# Big joyful flying flaps on ramp jumps!
			var air_f := 0.65 + sin(_bob_time * 26.0) * 0.78
			flap_l = air_f
			flap_r = air_f
		elif waiting_countdown:
			var eager := 0.22 + maxf(0.0, sin(_bob_time * 3.0)) * sin(_bob_time * 18.0) * 0.45
			flap_l = eager
			flap_r = eager
		elif finished:
			var win_f := 0.55 + sin(_bob_time * 16.0) * 0.65
			flap_l = win_f
			flap_r = win_f
		elif _obstacle_alert > 0.25:
			var nerv := 0.35 + sin(_bob_time * 28.0) * 0.48 * _obstacle_alert
			flap_l = nerv
			flap_r = nerv
		elif is_boosting:
			# Swept back + rapid happy flutter!
			var boost_f := 0.42 + sin(_bob_time * 22.0) * 0.38
			flap_l = boost_f
			flap_r = boost_f
			sweep = 0.45
		elif is_slow_water:
			# Energetic paddling motion!
			flap_l = 0.28 + sin(_bob_time * 12.0) * 0.48
			flap_r = 0.28 + cos(_bob_time * 12.0) * 0.48
		else:
			# Lively cruising + asymmetric balance wing in turns!
			var base_f := 0.14 + sin(_bob_time * (6.0 + speed_ratio * 4.0)) * 0.18
			flap_l = base_f + maxf(0.0, -_steer_visual) * 0.68
			flap_r = base_f + maxf(0.0, _steer_visual) * 0.68
			sweep = speed_ratio * 0.18

		if _shoot_recoil > 0.05:
			flap_l += _shoot_recoil * 0.65
			flap_r += _shoot_recoil * 0.65

		_wing_left.rotation.z = lerpf(_wing_left.rotation.z, -flap_l, delta * 15.0)
		_wing_right.rotation.z = lerpf(_wing_right.rotation.z, flap_r, delta * 15.0)
		_wing_left.rotation.y = lerpf(_wing_left.rotation.y, sweep, delta * 12.0)
		_wing_right.rotation.y = lerpf(_wing_right.rotation.y, -sweep, delta * 12.0)

	if _tail_pivot:
		# Happy wagging tail right in front of the chase camera!
		var wag_speed := 18.0 if (is_boosting or _happy_hop_timer > 0.0 or waiting_countdown) else (8.0 + speed_ratio * 6.0)
		var wag_amp := 0.48 if (is_boosting or _happy_hop_timer > 0.0) else 0.28
		_tail_pivot.rotation.y = sin(_bob_time * wag_speed) * wag_amp
		_tail_pivot.rotation.z = cos(_bob_time * wag_speed) * (wag_amp * 0.55)

	if _dizzy_stars:
		_dizzy_stars.visible = false

	if invuln_timer > 0.0:
		_visual_root.visible = int(_bob_time * 14.0) % 2 == 0
	else:
		_visual_root.visible = true

	if _nitro_flame:
		_nitro_flame.visible = (nitro_timer > 0.0 or double_speed_timer > 0.0)
		if _nitro_flame.visible:
			var flicker := 0.85 + sin(_bob_time * 35.0) * 0.22
			_nitro_flame.scale = Vector3(1.0, 1.0, flicker)

	var has_special := (double_speed_timer > 0.0 or unstoppable_timer > 0.0 or magnet_timer > 0.0)
	if _special_aura:
		_special_aura.visible = has_special
		if _special_aura.visible:
			_special_aura.rotate_y(delta * 4.5)

	if _shield_bubble:
		_shield_bubble.visible = shield_timer > 0.0
		if _shield_bubble.visible:
			_shield_bubble.rotate_y(delta * 2.5)


func _update_stun_ruckel_animation(delta: float) -> void:
	if _visual_root == null:
		return
	var shake_freq := 38.0
	var shake_amp := 0.28
	_visual_root.position = Vector3(
		sin(_bob_time * shake_freq) * shake_amp,
		absf(cos(_bob_time * shake_freq * 0.7)) * 0.22,
		cos(_bob_time * shake_freq * 1.1) * shake_amp * 0.6
	)
	_visual_root.rotation = Vector3(
		sin(_bob_time * 24.0) * 0.22,
		sin(_bob_time * 18.0) * 0.35,
		cos(_bob_time * 28.0) * 0.32
	)
	if _duck_root:
		_duck_root.rotate_y(delta * 10.0)
	if _wing_left and _wing_right:
		# Panic flapping while stunned!
		var panic := 0.55 + sin(_bob_time * 34.0) * 0.7
		_wing_left.rotation.z = -panic
		_wing_right.rotation.z = panic
	if _beak_lower:
		_beak_lower.rotation.x = -0.52
	if _dizzy_stars:
		_dizzy_stars.visible = true
		_dizzy_stars.rotate_y(delta * 6.5)
	if _wake_root:
		_wake_root.visible = false
	if _nitro_flame:
		_nitro_flame.visible = false


# --- External Gameplay Hooks ---

func trigger_ramp_jump(impulse: float, boost: float) -> void:
	if height_y > 0.8 or stun_timer > 0.0:
		return
	vertical_vel = impulse
	current_speed += boost
	_quack_timer = 0.55
	_squash_amount = 0.24
	if is_human:
		emit_signal("status_event", self, "Juhu!")


func enter_surface_zone(kind: String) -> void:
	if kind == "fast":
		_fast_zone_count += 1
	else:
		_slow_zone_count += 1


func exit_surface_zone(kind: String) -> void:
	if kind == "fast":
		_fast_zone_count = maxi(0, _fast_zone_count - 1)
	else:
		_slow_zone_count = maxi(0, _slow_zone_count - 1)


func get_active_surface_label() -> String:
	if _fast_zone_count > 0:
		return "Strömung!"
	if _slow_zone_count > 0:
		return "" if unstoppable_timer > 0.0 else "Flachwasser"
	return ""


func is_ignoring_obstacles() -> bool:
	return unstoppable_timer > 0.0 or shield_timer > 0.0 or height_y > 2.0


func apply_mini_curse(duration: float) -> void:
	if shield_timer > 0.0:
		return
	mini_timer = maxf(mini_timer, duration)
	if is_human:
		emit_signal("status_event", self, "Mini-Quak!")


func collect_soap_bubble(amount: float) -> void:
	var was_full := energy >= GameData.MAX_ENERGY
	energy = minf(GameData.MAX_ENERGY, energy + amount)
	_quack_timer = maxf(_quack_timer, 0.22)
	_happy_hop_timer = 0.35
	if is_human and not was_full and energy >= GameData.MAX_ENERGY:
		emit_signal("status_event", self, "%s bereit!" % duck_data.special_name)


func can_use_nitro() -> bool:
	return energy >= GameData.NITRO_ENERGY_COST and stun_timer <= 0.0


func can_shoot_simple() -> bool:
	return energy >= GameData.SIMPLE_SHOOT_ENERGY_COST and _shoot_cooldown <= 0.0 and stun_timer <= 0.0


func can_shoot_homing() -> bool:
	return energy >= GameData.HOMING_SHOOT_ENERGY_COST and _shoot_cooldown <= 0.0 and stun_timer <= 0.0


func can_use_special() -> bool:
	return energy >= GameData.MAX_ENERGY and stun_timer <= 0.0


func activate_nitro() -> bool:
	if not can_use_nitro():
		return false
	energy = maxf(0.0, energy - GameData.NITRO_ENERGY_COST)
	nitro_timer = maxf(nitro_timer, NITRO_DURATION)
	_quack_timer = maxf(_quack_timer, 0.45)
	_squash_amount = 0.18
	if is_human:
		emit_signal("status_event", self, "Turbo!")
	return true


func fire_simple_shot(angle_offset_rad: float = 0.0) -> bool:
	if not can_shoot_simple() or projectiles_parent == null:
		return false
	energy = maxf(0.0, energy - GameData.SIMPLE_SHOOT_ENERGY_COST)
	_shoot_cooldown = SHOOT_COOLDOWN
	_spawn_projectile(angle_offset_rad, false)
	return true


func fire_homing_shot(angle_offset_rad: float = 0.0, free_shot: bool = false) -> bool:
	if not free_shot:
		if not can_shoot_homing() or projectiles_parent == null:
			return false
		energy = maxf(0.0, energy - GameData.HOMING_SHOOT_ENERGY_COST)
		_shoot_cooldown = SHOOT_COOLDOWN
	elif projectiles_parent == null:
		return false
	_spawn_projectile(angle_offset_rad, true)
	return true


func fire_targeted_homing_shot(target: Node3D) -> void:
	if projectiles_parent == null or target == null or not is_instance_valid(target):
		return
	_quack_timer = maxf(_quack_timer, 0.45)
	_shoot_recoil = 1.0

	var proj := ProjectileScript.new()
	proj.shooter = self
	proj.set_locked_target(target)
	var to_t := target.global_position - global_position
	to_t.y = 0.0
	var dir := to_t.normalized() if to_t.length() > 0.1 else (-global_transform.basis.z).normalized()
	proj.direction = dir
	proj.racers_ref = all_racers
	projectiles_parent.add_child(proj)
	var spawn_pos := global_position + dir * 2.5 + Vector3(0, 0.95, 0)
	proj.global_position = spawn_pos
	emit_signal("projectile_spawned", self, spawn_pos, dir, true, target as Racer)


func _spawn_projectile(angle_offset_rad: float, homing: bool) -> void:
	_quack_timer = maxf(_quack_timer, 0.35)
	_shoot_recoil = 1.0

	var proj := ProjectileScript.new()
	proj.shooter = self
	proj.is_homing = homing
	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized().rotated(Vector3.UP, angle_offset_rad)
	proj.direction = forward
	proj.racers_ref = all_racers
	projectiles_parent.add_child(proj)
	var spawn_pos := global_position + proj.direction * 2.5 + Vector3(0, 0.95, 0)
	proj.global_position = spawn_pos
	emit_signal("projectile_spawned", self, spawn_pos, proj.direction, homing, null)


func activate_special() -> bool:
	if not can_use_special():
		return false
	energy = 0.0
	_quack_timer = 0.75
	_happy_hop_timer = 0.55
	_squash_amount = 0.25

	match duck_data.special_id:
		"double_speed":
			double_speed_timer = duck_data.special_duration
			if is_human:
				emit_signal("status_event", self, "Turbo-Quak!")
		"unstoppable":
			unstoppable_timer = duck_data.special_duration
			if is_human:
				emit_signal("status_event", self, "Wellenbrecher!")
		"bubble_barrage":
			emit_signal("special_triggered", self, "bubble_barrage")
		"bubble_magnet":
			magnet_timer = duck_data.special_duration
			if is_human:
				emit_signal("status_event", self, "Seifen-Magnet!")
		"aqua_shield":
			shield_timer = duck_data.special_duration
			if is_human:
				emit_signal("status_event", self, "Seifen-Schild!")
		"shockwave":
			nitro_timer = maxf(nitro_timer, 5.0)
			emit_signal("special_triggered", self, "shockwave")
		"swap_place":
			emit_signal("special_triggered", self, "swap_place")
		"mini_rivals":
			emit_signal("special_triggered", self, "mini_rivals")
		_:
			double_speed_timer = 10.0

	return true


func get_active_special_status() -> String:
	if double_speed_timer > 0.0:
		return "Turbo-Quak"
	if unstoppable_timer > 0.0:
		return "Wellenbrecher"
	if magnet_timer > 0.0:
		return "Seifen-Magnet"
	if shield_timer > 0.0:
		return "Seifen-Schild"
	return ""


func trigger_stun(reason: String = "Autsch!", source: String = "projectile") -> void:
	if stun_timer > 0.0 or invuln_timer > 0.0 or not race_started:
		return
	if shield_timer > 0.0:
		if is_human:
			emit_signal("status_event", self, "Abgewehrt!")
		return
	if source == "obstacle" and unstoppable_timer > 0.0:
		return

	stun_timer = GameData.STUN_DURATION
	nitro_timer = 0.0
	current_speed = 0.0
	if is_human:
		emit_signal("status_event", self, reason)


# --- Difficulty-Scaled AI Steering, Obstacle Avoidance & Attacks ---

func _compute_ai_controls(delta: float) -> Vector2:
	if track_curve == null:
		return Vector2(1.0, 0.0)

	_ai_lane_timer -= delta
	if _ai_lane_timer <= 0.0:
		_ai_lane_timer = randf_range(2.2, 4.5)
		_ai_lane_offset = randf_range(-0.55, 0.55)
		_ai_split_side = -1.0 if randf() < 0.5 else 1.0

	var curr_offset := _prev_track_t * track_length if _prev_track_t > 0.0 else _get_closest_track_offset()
	var lookahead := fmod(curr_offset + 22.0, track_length)
	var look_t := lookahead / track_length
	var target_pos := track_curve.sample_baked(lookahead)
	var next_pos := track_curve.sample_baked(fmod(lookahead + 2.5, track_length))
	var tangent := (next_pos - target_pos).normalized()
	var right := tangent.cross(Vector3.UP).normalized()

	var eff_half_w := get_effective_half_width(look_t)
	var lane := _ai_lane_offset

	# In split sections, steer cleanly onto either left or right branch
	if track_data != null:
		for split in track_data.split_sections:
			if look_t >= float(split["t_start"]) and look_t <= float(split["t_end"]):
				lane = _ai_split_side * 0.62
				break

	target_pos += right * (lane * eff_half_w * 0.72)

	var to_target := target_pos - global_position
	to_target.y = 0.0
	if to_target.length() < 0.1:
		return Vector2(1.0, 0.0)

	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()

	var angle := forward.signed_angle_to(to_target.normalized(), Vector3.UP)
	var steer := clampf(angle * 2.2, -1.0, 1.0)

	# Active Obstacle Avoidance scaled by AI difficulty
	var avoid_strength := float(ai_config.get("avoid_strength", 0.75))
	var avoid_range := float(ai_config.get("avoid_range", 20.0))
	if unstoppable_timer <= 0.0 and avoid_strength > 0.05:
		var nearest_obs: Node3D = null
		var nearest_d_sq := avoid_range * avoid_range
		var obs_list := all_obstacles if not all_obstacles.is_empty() else get_tree().get_nodes_in_group("obstacles")
		for obs in obs_list:
			if not is_instance_valid(obs):
				continue
			var d_vec: Vector3 = obs.global_position - global_position
			d_vec.y = 0.0
			var dist_sq := d_vec.length_squared()
			if dist_sq > 2.25 and dist_sq < nearest_d_sq:
				var dist := sqrt(dist_sq)
				if forward.dot(d_vec / dist) > 0.78:
					nearest_d_sq = dist_sq
					nearest_obs = obs
		if nearest_obs != null:
			var nearest_d := sqrt(nearest_d_sq)
			var obs_dir: Vector3 = (nearest_obs.global_position - global_position)
			obs_dir.y = 0.0
			var obs_angle := forward.signed_angle_to(obs_dir.normalized(), Vector3.UP)
			# Steer AWAY from obstacle
			var evade_dir := -1.0 if obs_angle >= 0.0 else 1.0
			var urgency := clampf(1.0 - (nearest_d / avoid_range), 0.2, 1.0)
			steer = clampf(steer + evade_dir * avoid_strength * urgency, -1.0, 1.0)

	var throttle := 0.74 if absf(angle) > 0.75 else 1.0
	return Vector2(throttle, steer)


func _handle_ai_abilities() -> void:
	var special_chance := float(ai_config.get("special_chance", 0.06))
	if can_use_special() and randf() < special_chance:
		activate_special()
		return

	# Aggressive soap-bubble attacks scaled by AI difficulty
	var shoot_chance := float(ai_config.get("shoot_chance", 0.065))
	var shoot_cone := float(ai_config.get("shoot_cone", 0.87))
	var aim_err := float(ai_config.get("shoot_aim_error", 0.07))

	if (can_shoot_homing() or can_shoot_simple()) and randf() < shoot_chance:
		var forward := -global_transform.basis.z
		forward.y = 0.0
		forward = forward.normalized()
		for r in all_racers:
			if r == self or r == null or not is_instance_valid(r):
				continue
			var diff: Vector3 = r.global_position - global_position
			diff.y = 0.0
			var dist := diff.length()
			if dist < 44.0 and dist > 3.5:
				var dir_to_r := diff.normalized()
				var dot := forward.dot(dir_to_r)
				if dot > shoot_cone:
					var aim_angle := forward.signed_angle_to(dir_to_r, Vector3.UP)
					aim_angle += randf_range(-aim_err, aim_err)
					if can_shoot_homing() and (dist > 18.0 or randf() < 0.65):
						fire_homing_shot(aim_angle, false)
					elif can_shoot_simple():
						fire_simple_shot(aim_angle)
					return

	# Use nitro occasionally when below 75% energy so AI also builds up for specials
	if can_use_nitro() and energy < 75.0 and nitro_timer <= 0.0 and double_speed_timer <= 0.0 and randf() < 0.012:
		activate_nitro()
