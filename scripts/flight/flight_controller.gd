class_name FlightController
extends Node

## Arcade-smooth 6-DOF Star Wars space fighter controller for the TIE Phantom.
## Features virtual-joystick mouse steering with deadzone & power curve, keyboard
## pitch/yaw/roll/strafe, twin-ion afterburner boost, coordinated auto-banking,
## evasive 360-degree snap barrel roll, and gimbal-lock-free quaternion/basis physics.

const AIM_DEADZONE: float = 0.045
const AIM_CURVE_EXPONENT: float = 1.45

const CRUISE_SPEED: float = 105.0
const BOOST_SPEED: float = 195.0
const STRAFE_SPEED: float = 24.0
const MIN_THROTTLE: float = -0.25
const MAX_THROTTLE: float = 1.0
const INITIAL_THROTTLE: float = 0.42
const THROTTLE_RATE: float = 0.78
const BRAKE_RATE: float = 2.6

const BOOST_MAX_ENERGY: float = 100.0
const BOOST_DRAIN_RATE: float = 26.0
const BOOST_RECHARGE_RATE: float = 16.0
const BOOST_RECHARGE_DELAY: float = 0.75
const BOOST_MIN_REENGAGE: float = 10.0

const MAX_PITCH_RATE: float = 2.05
const MAX_YAW_RATE: float = 1.85
const MAX_ROLL_RATE: float = 2.6
const AUTO_BANK_FACTOR: float = 0.55
const ANGULAR_RESPONSE: float = 8.5

const VELOCITY_GRIP_CRUISE: float = 5.5
const VELOCITY_GRIP_BOOST: float = 8.2

const BARREL_ROLL_DURATION: float = 0.55
const BARREL_ROLL_COOLDOWN: float = 0.25
const BARREL_DODGE_SPEED: float = 36.0

var _ship: Node3D = null
var _active: bool = true

var _velocity: Vector3 = Vector3.ZERO
var _angular_vel: Vector3 = Vector3.ZERO
var _throttle: float = INITIAL_THROTTLE
var _braking_to_stop: bool = false

var _boost_energy: float = BOOST_MAX_ENERGY
var _boost_recharge_timer: float = 0.0
var _boost_depleted_lock: bool = false
var _is_boosting: bool = false

var _aim_ndc: Vector2 = Vector2.ZERO
var _has_mouse_pos: bool = false
var _last_mouse_pos: Vector2 = Vector2.ZERO

var _mouse_left_held: bool = false
var _pending_fire_tap: bool = false
var _current_fire_mode: int = GameConfig.FireMode.ALTERNATING

var _pending_cloak_toggle: bool = false
var _pending_camera_toggle_3p: bool = false
var _pending_camera_cycle: bool = false
var _pending_fire_mode: int = -1
var _pending_reset_targets: bool = false
var _pending_toggle_help: bool = false
var _pending_toggle_mute: bool = false
var _pending_barrel_roll: bool = false

var _barrel_rolling: bool = false
var _barrel_roll_elapsed: float = 0.0
var _barrel_roll_prev_angle: float = 0.0
var _barrel_roll_dir: float = 1.0
var _barrel_roll_alt: float = 1.0
var _barrel_roll_cooldown_timer: float = 0.0
var _barrel_dodge_axis: Vector3 = Vector3.RIGHT


func setup(ship: Node3D) -> void:
	_ship = ship
	_throttle = INITIAL_THROTTLE
	_braking_to_stop = false
	_boost_energy = BOOST_MAX_ENERGY
	_boost_recharge_timer = 0.0
	_boost_depleted_lock = false
	_is_boosting = false
	_angular_vel = Vector3.ZERO
	_aim_ndc = Vector2.ZERO
	_has_mouse_pos = false
	_barrel_rolling = false
	_barrel_roll_elapsed = 0.0
	_barrel_roll_prev_angle = 0.0
	_barrel_roll_cooldown_timer = 0.0
	_clear_pending_triggers()

	if is_instance_valid(_ship):
		var forward: Vector3 = -_ship.global_transform.basis.z.normalized()
		_velocity = forward * (CRUISE_SPEED * _throttle)
	else:
		_velocity = Vector3.ZERO


func set_active(enabled: bool) -> void:
	_active = enabled
	if not _active:
		_mouse_left_held = false
		_is_boosting = false
		_clear_pending_triggers()


func handle_input_event(event: InputEvent, viewport_size: Vector2) -> void:
	if not _active or event == null:
		return

	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		_last_mouse_pos = motion.position
		_has_mouse_pos = true
		_update_aim_ndc_from_pos(_last_mouse_pos, viewport_size)
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_left_held = mb.pressed
			if mb.pressed:
				_pending_fire_tap = true
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_pending_cloak_toggle = true
		return

	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if not key_ev.pressed or key_ev.echo:
			return

		match key_ev.keycode:
			KEY_B, KEY_CTRL:
				_pending_cloak_toggle = true
			KEY_C, KEY_F5:
				_pending_camera_toggle_3p = true
			KEY_V:
				_pending_camera_cycle = true
			KEY_F:
				_current_fire_mode = (_current_fire_mode + 1) % 3
				_pending_fire_mode = _current_fire_mode
			KEY_1, KEY_KP_1:
				_current_fire_mode = GameConfig.FireMode.ALTERNATING
				_pending_fire_mode = _current_fire_mode
			KEY_2, KEY_KP_2:
				_current_fire_mode = GameConfig.FireMode.LINKED
				_pending_fire_mode = _current_fire_mode
			KEY_3, KEY_KP_3:
				_current_fire_mode = GameConfig.FireMode.SALVO
				_pending_fire_mode = _current_fire_mode
			KEY_T:
				_pending_reset_targets = true
			KEY_H:
				_pending_toggle_help = true
			KEY_M:
				_pending_toggle_mute = true
			KEY_R:
				_pending_barrel_roll = true
			KEY_SPACE:
				_pending_fire_tap = true
			KEY_X:
				_braking_to_stop = true
			KEY_ESCAPE, KEY_TAB:
				_aim_ndc = Vector2.ZERO
				_has_mouse_pos = false


func update_flight(delta: float, viewport_size: Vector2) -> Dictionary:
	var cloak_toggled: bool = _pending_cloak_toggle
	var camera_toggle_3p: bool = _pending_camera_toggle_3p
	var camera_cycled: bool = _pending_camera_cycle
	var fire_mode_changed: int = _pending_fire_mode
	var reset_targets: bool = _pending_reset_targets
	var toggle_help: bool = _pending_toggle_help
	var toggle_mute: bool = _pending_toggle_mute
	var wants_barrel_roll: bool = _pending_barrel_roll
	var fire_tap: bool = _pending_fire_tap
	_clear_pending_triggers()

	if not _active or not is_instance_valid(_ship) or delta <= 0.0:
		return {
			"velocity": _velocity,
			"angular_vel": Vector3.ZERO,
			"throttle": _throttle,
			"speed": _velocity.length(),
			"is_boosting": false,
			"boost_energy": _boost_energy,
			"pitch_input": 0.0,
			"yaw_input": 0.0,
			"roll_input": 0.0,
			"aim_ndc": _aim_ndc,
			"firing": false,
			"cloak_toggled": false,
			"camera_cycled": false,
			"fire_mode_changed": -1,
			"reset_targets": false,
			"toggle_help": false,
			"toggle_mute": false,
			"barrel_rolling": false,
		}

	if _has_mouse_pos:
		_update_aim_ndc_from_pos(_last_mouse_pos, viewport_size)

	# 1. Virtual-joystick mouse steering + Arrow key steering
	var mouse_yaw: float = _apply_response_curve(_aim_ndc.x)
	var mouse_pitch: float = _apply_response_curve(-_aim_ndc.y)

	var key_pitch: float = (1.0 if Input.is_key_pressed(KEY_UP) else 0.0) - (1.0 if Input.is_key_pressed(KEY_DOWN) else 0.0)
	var key_yaw: float = (1.0 if Input.is_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_key_pressed(KEY_LEFT) else 0.0)

	var pitch_input: float = clampf(mouse_pitch + key_pitch, -1.0, 1.0)
	var yaw_input: float = clampf(mouse_yaw + key_yaw, -1.0, 1.0)

	# 2. Manual Roll (A / D) + Automatic Coordinated Banking
	var manual_roll: float = (1.0 if Input.is_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) else 0.0)
	var manual_roll_active: bool = absf(manual_roll) > 0.01

	# 3. Throttle (W / S / X)
	var throttle_up: bool = Input.is_key_pressed(KEY_W)
	var throttle_down: bool = Input.is_key_pressed(KEY_S)
	var brake_held: bool = Input.is_key_pressed(KEY_X)

	if throttle_up or throttle_down:
		_braking_to_stop = false
		var throttle_dir: float = (1.0 if throttle_up else 0.0) - (1.0 if throttle_down else 0.0)
		_throttle = clampf(_throttle + throttle_dir * THROTTLE_RATE * delta, MIN_THROTTLE, MAX_THROTTLE)
	elif brake_held or _braking_to_stop:
		_throttle = move_toward(_throttle, 0.0, BRAKE_RATE * delta)
		if is_zero_approx(_throttle):
			_throttle = 0.0
			_braking_to_stop = false

	# 4. Twin-Ion Afterburner Boost (Shift)
	var boost_pressed: bool = Input.is_key_pressed(KEY_SHIFT)
	if boost_pressed:
		_braking_to_stop = false

	if _boost_depleted_lock and _boost_energy >= BOOST_MIN_REENGAGE:
		_boost_depleted_lock = false

	if boost_pressed and not _boost_depleted_lock and _boost_energy > 0.0:
		_is_boosting = true
		_boost_energy = maxf(0.0, _boost_energy - BOOST_DRAIN_RATE * delta)
		_boost_recharge_timer = BOOST_RECHARGE_DELAY
		if _boost_energy <= 0.0:
			_boost_depleted_lock = true
			_is_boosting = false
	else:
		_is_boosting = false
		if _boost_recharge_timer > 0.0:
			_boost_recharge_timer = maxf(0.0, _boost_recharge_timer - delta)
		else:
			_boost_energy = minf(BOOST_MAX_ENERGY, _boost_energy + BOOST_RECHARGE_RATE * delta)

	# 5. Evasive 360-degree Snap Barrel Roll (R)
	if _barrel_roll_cooldown_timer > 0.0:
		_barrel_roll_cooldown_timer = maxf(0.0, _barrel_roll_cooldown_timer - delta)

	if wants_barrel_roll and not _barrel_rolling and _barrel_roll_cooldown_timer <= 0.0:
		_start_barrel_roll(manual_roll, yaw_input)

	var barrel_roll_delta_angle: float = 0.0
	var barrel_dodge_vel: Vector3 = Vector3.ZERO
	if _barrel_rolling:
		_barrel_roll_elapsed += delta
		var u: float = clampf(_barrel_roll_elapsed / BARREL_ROLL_DURATION, 0.0, 1.0)
		# Smooth raised-cosine integral: starts & ends at 0 angular speed, rotates exact TAU (360 deg)
		var cumulative_angle: float = TAU * u - sin(TAU * u)
		var step_angle: float = cumulative_angle - _barrel_roll_prev_angle
		_barrel_roll_prev_angle = cumulative_angle
		# Negative Z rotation rolls right; positive Z rotation rolls left
		barrel_roll_delta_angle = -_barrel_roll_dir * step_angle
		barrel_dodge_vel = _barrel_dodge_axis * (sin(PI * u) * BARREL_DODGE_SPEED)

		if u >= 1.0:
			_barrel_rolling = false
			_barrel_roll_cooldown_timer = BARREL_ROLL_COOLDOWN

	# 6. Smooth Angular Velocity & Gimbal-Lock-Free Local Basis Rotations
	var target_pitch_rate: float = pitch_input * MAX_PITCH_RATE
	var target_yaw_rate: float = -yaw_input * MAX_YAW_RATE
	var target_roll_rate: float = 0.0
	var reported_roll_input: float = 0.0

	if manual_roll_active:
		target_roll_rate = -manual_roll * MAX_ROLL_RATE
		reported_roll_input = manual_roll
	else:
		# Subtle coordinated banking into dogfight turns (-yaw * 0.55)
		target_roll_rate = -yaw_input * AUTO_BANK_FACTOR
		reported_roll_input = clampf(yaw_input * (AUTO_BANK_FACTOR / MAX_ROLL_RATE), -1.0, 1.0)

	if _barrel_rolling:
		reported_roll_input = _barrel_roll_dir

	var target_ang_vel: Vector3 = Vector3(target_pitch_rate, target_yaw_rate, target_roll_rate)
	var ang_alpha: float = 1.0 - exp(-ANGULAR_RESPONSE * delta)
	_angular_vel = _angular_vel.lerp(target_ang_vel, ang_alpha)

	var pitch_step: float = _angular_vel.x * delta
	var yaw_step: float = _angular_vel.y * delta
	var roll_step: float = (_angular_vel.z * delta) + barrel_roll_delta_angle

	if absf(yaw_step) > 0.000001:
		_ship.rotate_object_local(Vector3.UP, yaw_step)
	if absf(pitch_step) > 0.000001:
		_ship.rotate_object_local(Vector3.RIGHT, pitch_step)
	if absf(roll_step) > 0.000001:
		_ship.rotate_object_local(Vector3.BACK, roll_step)

	_ship.basis = _ship.basis.orthonormalized()

	# 7. Lateral Micro-Thruster Strafe (Q / E) & Arcade-Grip Velocity Blending
	var strafe_input: float = (1.0 if Input.is_key_pressed(KEY_E) else 0.0) - (1.0 if Input.is_key_pressed(KEY_Q) else 0.0)
	var ship_basis: Basis = _ship.global_transform.basis
	var forward_dir: Vector3 = -ship_basis.z
	var right_dir: Vector3 = ship_basis.x

	var target_forward_speed: float = BOOST_SPEED if _is_boosting else (_throttle * CRUISE_SPEED)
	var target_velocity: Vector3 = (forward_dir * target_forward_speed) + (right_dir * (strafe_input * STRAFE_SPEED)) + barrel_dodge_vel

	var grip_rate: float = VELOCITY_GRIP_BOOST if _is_boosting else VELOCITY_GRIP_CRUISE
	var vel_alpha: float = 1.0 - exp(-grip_rate * delta)
	_velocity = _velocity.lerp(target_velocity, vel_alpha)

	_ship.global_position += _velocity * delta

	# 8. Continuous Firing Check (LMB or Space)
	var mouse_lmb_now: bool = _mouse_left_held and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_mouse_left_held = false
	var firing: bool = mouse_lmb_now or fire_tap or Input.is_key_pressed(KEY_SPACE)

	return {
		"velocity": _velocity,
		"angular_vel": _angular_vel,
		"throttle": _throttle,
		"speed": _velocity.length(),
		"is_boosting": _is_boosting,
		"boost_energy": _boost_energy,
		"pitch_input": pitch_input,
		"yaw_input": yaw_input,
		"roll_input": reported_roll_input,
		"aim_ndc": _aim_ndc,
		"firing": firing,
		"cloak_toggled": cloak_toggled,
		"camera_toggle_3p": camera_toggle_3p,
		"camera_cycled": camera_cycled,
		"fire_mode_changed": fire_mode_changed,
		"reset_targets": reset_targets,
		"toggle_help": toggle_help,
		"toggle_mute": toggle_mute,
		"barrel_rolling": _barrel_rolling,
	}


func _update_aim_ndc_from_pos(pos: Vector2, viewport_size: Vector2) -> void:
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		return
	var nx: float = clampf((pos.x / viewport_size.x) * 2.0 - 1.0, -1.0, 1.0)
	var ny: float = clampf((pos.y / viewport_size.y) * 2.0 - 1.0, -1.0, 1.0)
	_aim_ndc = Vector2(nx, ny)


func _apply_response_curve(value: float) -> float:
	var mag: float = absf(value)
	if mag <= AIM_DEADZONE:
		return 0.0
	var normalized: float = clampf((mag - AIM_DEADZONE) / (1.0 - AIM_DEADZONE), 0.0, 1.0)
	return signf(value) * pow(normalized, AIM_CURVE_EXPONENT)


func _start_barrel_roll(manual_roll: float, yaw_input: float) -> void:
	if absf(manual_roll) > 0.1:
		_barrel_roll_dir = signf(manual_roll)
	elif absf(yaw_input) > 0.12:
		_barrel_roll_dir = signf(yaw_input)
	else:
		_barrel_roll_dir = _barrel_roll_alt
		_barrel_roll_alt = -_barrel_roll_alt

	_barrel_rolling = true
	_barrel_roll_elapsed = 0.0
	_barrel_roll_prev_angle = 0.0
	if is_instance_valid(_ship):
		_barrel_dodge_axis = (_ship.global_transform.basis.x * _barrel_roll_dir).normalized()
	else:
		_barrel_dodge_axis = Vector3.RIGHT * _barrel_roll_dir


func _clear_pending_triggers() -> void:
	_pending_cloak_toggle = false
	_pending_camera_toggle_3p = false
	_pending_camera_cycle = false
	_pending_fire_mode = -1
	_pending_reset_targets = false
	_pending_toggle_help = false
	_pending_toggle_mute = false
	_pending_barrel_roll = false
	_pending_fire_tap = false
