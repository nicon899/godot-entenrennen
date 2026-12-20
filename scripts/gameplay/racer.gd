class_name Racer
extends CharacterBody3D

signal lap_changed(racer: Racer, new_lap: int)
signal finished_race(racer: Racer)
signal status_event(racer: Racer, message: String)

const VisualBuilder = preload("res://scripts/visuals/racer_visual_builder.gd")
const ProjectileScript = preload("res://scripts/gameplay/projectile.gd")

const NITRO_DURATION: float = 2.0
const NITRO_SPEED_MULT: float = 1.45
const POST_STUN_INVULN: float = 1.6
const SHOOT_COOLDOWN: float = 0.7

var is_player: bool = false
var racer_name: String = "Ente"
var duck_data = null
var boat_data = null

# Track references set by RaceManager
var track_curve: Curve3D = null
var track_length: float = 1.0
var track_width: float = 16.0
var all_racers: Array = []
var projectiles_parent: Node3D = null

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
var special_timer: float = 0.0
var stun_timer: float = 0.0
var invuln_timer: float = 0.0
var _shoot_cooldown: float = 0.0

# Physics & visuals
var current_speed: float = 0.0
var _visual_root: Node3D
var _duck_root: Node3D
var _nitro_flame: Node3D
var _special_aura: Node3D
var _bob_time: float = 0.0
var _steer_visual: float = 0.0

# AI state
var _ai_lane_offset: float = 0.0
var _ai_lane_timer: float = 0.0
var _ai_skill: float = 0.92


func setup(p_is_player: bool, p_duck, p_boat, p_curve: Curve3D, p_track_width: float, p_proj_parent: Node3D) -> void:
	is_player = p_is_player
	duck_data = p_duck
	boat_data = p_boat
	racer_name = p_duck.display_name
	track_curve = p_curve
	track_length = maxf(1.0, p_curve.get_baked_length())
	track_width = p_track_width
	projectiles_parent = p_proj_parent
	_ai_lane_offset = randf_range(-0.42, 0.42)
	_ai_skill = randf_range(0.86, 0.99)


func _ready() -> void:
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
		_nitro_flame = parts["nitro_flame"]
		_special_aura = parts["special_aura"]
		add_child(_visual_root)

	_bob_time = randf() * TAU


func _physics_process(delta: float) -> void:
	_bob_time += delta
	_update_timers(delta)

	if not race_started:
		_update_visual_animation(delta, 0.0)
		return

	if stun_timer > 0.0:
		# 3-second penalty: stop boat & play Ruckel-Animation
		current_speed = move_toward(current_speed, 0.0, 40.0 * delta)
		velocity = Vector3.ZERO
		_update_stun_ruckel_animation(delta)
		_update_track_progress()
		return

	var throttle: float = 0.0
	var steer: float = 0.0

	if is_player and not finished:
		throttle = Input.get_axis("brake", "accelerate")
		steer = Input.get_axis("steer_right", "steer_left")
		_handle_player_abilities()
	else:
		var ai_ctrl := _compute_ai_controls(delta)
		throttle = ai_ctrl.x
		steer = ai_ctrl.y
		if not finished:
			_handle_ai_abilities()

	_apply_boat_physics(delta, throttle, steer)
	_keep_within_track_bounds(delta)
	_update_track_progress()
	_update_visual_animation(delta, steer)


func _update_timers(delta: float) -> void:
	if nitro_timer > 0.0:
		nitro_timer = maxf(0.0, nitro_timer - delta)
	if special_timer > 0.0:
		special_timer = maxf(0.0, special_timer - delta)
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


func _handle_player_abilities() -> void:
	if Input.is_action_just_pressed("special"):
		activate_special()
	if Input.is_action_just_pressed("nitro"):
		activate_nitro()
	if Input.is_action_just_pressed("shoot"):
		fire_shot()


func _apply_boat_physics(delta: float, throttle: float, steer: float) -> void:
	var base_max: float = boat_data.max_speed
	var base_accel: float = boat_data.acceleration
	var base_handling: float = boat_data.handling

	if not is_player:
		base_max *= _ai_skill

	# Speed multipliers from Nitro and Special Power
	var speed_mult: float = 1.0
	if special_timer > 0.0:
		speed_mult *= duck_data.special_speed_multiplier
	if nitro_timer > 0.0:
		speed_mult *= NITRO_SPEED_MULT

	var effective_max: float = base_max * speed_mult
	var effective_accel: float = base_accel * (1.6 if (nitro_timer > 0.0 or special_timer > 0.0) else 1.0)

	# Auto-boost forward during nitro or special
	if nitro_timer > 0.0 or special_timer > 0.0:
		throttle = maxf(throttle, 1.0)

	if throttle > 0.05:
		current_speed = move_toward(current_speed, effective_max * throttle, effective_accel * delta)
	elif throttle < -0.05:
		current_speed = move_toward(current_speed, -base_max * 0.35, effective_accel * 1.4 * delta)
	else:
		# Water drag
		current_speed = move_toward(current_speed, 0.0, base_accel * 0.55 * delta)

	# Steering (responsive on water, slight speed factor)
	var turn_factor := clampf(absf(current_speed) / 8.0, 0.35, 1.0)
	var reverse_sign := -1.0 if current_speed < -0.5 else 1.0
	rotate_y(steer * base_handling * turn_factor * reverse_sign * delta)

	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()

	velocity = forward * current_speed
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0


func _keep_within_track_bounds(delta: float) -> void:
	if track_curve == null:
		return
	var offset := track_curve.get_closest_offset(global_position)
	var center := track_curve.sample_baked(offset)
	var diff := global_position - center
	diff.y = 0.0
	var max_dist := (track_width * 0.5) - 1.2
	if diff.length() > max_dist:
		var clamped := center + diff.normalized() * max_dist
		global_position.x = clamped.x
		global_position.z = clamped.z
		# Slight slowdown when scraping the buoy border
		current_speed = move_toward(current_speed, current_speed * 0.85, 18.0 * delta)


func _update_track_progress() -> void:
	if track_curve == null:
		return
	var offset := track_curve.get_closest_offset(global_position)
	var new_t := clampf(offset / track_length, 0.0, 1.0)

	if new_t > 0.35 and new_t < 0.65:
		_passed_halfway = true

	# Detect crossing the finish line forward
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

	# Gentle water bobbing + pitch with speed
	var bob := sin(_bob_time * 4.2) * 0.08
	_visual_root.position = _visual_root.position.lerp(Vector3(0.0, bob, 0.0), delta * 10.0)

	_steer_visual = lerpf(_steer_visual, steer, delta * 8.0)
	var speed_ratio := clampf(current_speed / maxf(1.0, boat_data.max_speed), 0.0, 2.0)
	var target_roll := _steer_visual * 0.26
	var target_pitch := speed_ratio * 0.08
	_visual_root.rotation.z = lerpf(_visual_root.rotation.z, target_roll, delta * 10.0)
	_visual_root.rotation.x = lerpf(_visual_root.rotation.x, target_pitch, delta * 10.0)
	_visual_root.rotation.y = lerpf(_visual_root.rotation.y, 0.0, delta * 10.0)

	# Blink slightly during brief post-stun invulnerability
	if invuln_timer > 0.0:
		_visual_root.visible = int(invuln_timer * 14.0) % 2 == 0
	else:
		_visual_root.visible = true

	# Nitro flame
	if _nitro_flame:
		_nitro_flame.visible = nitro_timer > 0.0
		if _nitro_flame.visible:
			var flicker := 0.85 + sin(_bob_time * 35.0) * 0.22
			_nitro_flame.scale = Vector3(1.0, 1.0, flicker)

	# Special power golden aura
	if _special_aura:
		_special_aura.visible = special_timer > 0.0
		if _special_aura.visible:
			_special_aura.rotate_y(delta * 4.0)


func _update_stun_ruckel_animation(delta: float) -> void:
	if _visual_root == null:
		return
	# Vivid Ruckel-Animation (shaking boat + spinning duck for 3 seconds)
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
		_duck_root.rotate_y(delta * 11.0)
	if _nitro_flame:
		_nitro_flame.visible = false


# --- Energy & Abilities API ---

func collect_soap_bubble(amount: float) -> void:
	var was_full := energy >= GameData.MAX_ENERGY
	energy = minf(GameData.MAX_ENERGY, energy + amount)
	if is_player and not was_full and energy >= GameData.MAX_ENERGY:
		emit_signal("status_event", self, "SPEZIALKRAFT BEREIT! [Q / Shift]")


func can_use_nitro() -> bool:
	return energy >= GameData.NITRO_ENERGY_COST and stun_timer <= 0.0


func can_shoot() -> bool:
	return energy >= GameData.SHOOT_ENERGY_COST and _shoot_cooldown <= 0.0 and stun_timer <= 0.0


func can_use_special() -> bool:
	return energy >= GameData.MAX_ENERGY and stun_timer <= 0.0


func activate_nitro() -> bool:
	if not can_use_nitro():
		return false
	energy = maxf(0.0, energy - GameData.NITRO_ENERGY_COST)
	nitro_timer = NITRO_DURATION
	if is_player:
		emit_signal("status_event", self, "NITRO-SCHUB!")
	return true


func fire_shot() -> bool:
	if not can_shoot() or projectiles_parent == null:
		return false
	energy = maxf(0.0, energy - GameData.SHOOT_ENERGY_COST)
	_shoot_cooldown = SHOOT_COOLDOWN

	var proj := ProjectileScript.new()
	proj.shooter = self
	var forward := -global_transform.basis.z
	forward.y = 0.0
	proj.direction = forward.normalized()
	proj.racers_ref = all_racers
	projectiles_parent.add_child(proj)
	proj.global_position = global_position + proj.direction * 2.4 + Vector3(0, 0.95, 0)

	if is_player:
		emit_signal("status_event", self, "SEIFEN-SCHUSS!")
	return true


func activate_special() -> bool:
	if not can_use_special():
		return false
	energy = 0.0
	# Initial special power for all ducks: 2x speed for 20 seconds
	# Structured via duck_data so per-duck specials can be branched here later
	match duck_data.special_id:
		"double_speed", _:
			special_timer = duck_data.special_duration
	if is_player:
		emit_signal("status_event", self, "%s: DOPPELTE GESCHWINDIGKEIT!" % duck_data.special_name.to_upper())
	return true


func trigger_stun(reason: String = "Getroffen!") -> void:
	if stun_timer > 0.0 or invuln_timer > 0.0 or not race_started:
		return
	stun_timer = GameData.STUN_DURATION
	nitro_timer = 0.0
	current_speed = 0.0
	if is_player:
		emit_signal("status_event", self, "%s (-3s)" % reason)


# --- AI Steering & Ability Logic ---

func _compute_ai_controls(delta: float) -> Vector2:
	if track_curve == null:
		return Vector2(1.0, 0.0)

	_ai_lane_timer -= delta
	if _ai_lane_timer <= 0.0:
		_ai_lane_timer = randf_range(2.0, 4.5)
		_ai_lane_offset = randf_range(-0.48, 0.48)

	var curr_offset := track_curve.get_closest_offset(global_position)
	var lookahead := fmod(curr_offset + 18.0, track_length)
	var target_pos := track_curve.sample_baked(lookahead)
	var next_pos := track_curve.sample_baked(fmod(lookahead + 2.0, track_length))
	var tangent := (next_pos - target_pos).normalized()
	var right := tangent.cross(Vector3.UP).normalized()
	target_pos += right * (_ai_lane_offset * track_width * 0.42)

	var to_target := target_pos - global_position
	to_target.y = 0.0
	if to_target.length() < 0.1:
		return Vector2(1.0, 0.0)

	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()

	var angle := forward.signed_angle_to(to_target.normalized(), Vector3.UP)
	var steer := clampf(angle * 2.2, -1.0, 1.0)
	var throttle := 0.72 if absf(angle) > 0.75 else 1.0
	return Vector2(throttle, steer)


func _handle_ai_abilities() -> void:
	if can_use_special():
		activate_special()
		return
	# Shoot if a rival is directly ahead
	if can_shoot() and randf() < 0.03:
		var forward := -global_transform.basis.z
		forward.y = 0.0
		forward = forward.normalized()
		for r in all_racers:
			if r == self or r == null:
				continue
			var diff: Vector3 = r.global_position - global_position
			diff.y = 0.0
			if diff.length() < 28.0 and diff.length() > 3.0 and forward.dot(diff.normalized()) > 0.88:
				fire_shot()
				return
	# Use nitro occasionally on straights (save for special half the time)
	if can_use_nitro() and energy < 80.0 and nitro_timer <= 0.0 and special_timer <= 0.0 and randf() < 0.008:
		activate_nitro()
