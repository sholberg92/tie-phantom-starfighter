class_name FlightController
extends Node

## Star Wars: Squadrons-inspired 6-DOF space fighter controller for the TIE Phantom.
## - Captured relative mouse driving a tight bounded virtual flight stick with smart
##   auto-stabilizing recenter (locks rock-steady for surgical aiming; holds outer rim
##   smoothly for sustained high-G loops).
## - Zero reverse: W increases throttle, S decreases speed down to 0 m/s stop, X snaps
##   toward the classic 50% agility sweet spot for maximum turn rate.
## - High angular damping & tight arcade flight rails (zero loosey-goosey wobble/drift).

const STICK_SENSITIVITY: float = 0.0040
const STICK_DEADZONE: float = 0.06
const STICK_CURVE_EXPONENT: float = 1.55
const STICK_IDLE_DELAY: float = 0.045
const STICK_PRECISION_RADIUS: float = 0.62
const STICK_RECENTER_PRECISION: float = 6.2
const STICK_RECENTER_OUTER: float = 0.45

const CRUISE_SPEED: float = 115.0
const BOOST_SPEED: float = 205.0
const STRAFE_SPEED: float = 22.0
const MIN_THROTTLE: float = 0.0
const MAX_THROTTLE: float = 1.0
const SWEET_SPOT_THROTTLE: float = 0.50
const INITIAL_THROTTLE: float = 0.50
const THROTTLE_RATE: float = 0.85
const SWEET_SPOT_RATE: float = 2.8

const BOOST_MAX_ENERGY: float = 100.0
const BOOST_DRAIN_RATE: float = 25.0
const BOOST_RECHARGE_RATE: float = 16.0
const BOOST_RECHARGE_DELAY: float = 0.70
const BOOST_MIN_REENGAGE: float = 10.0

const MAX_PITCH_RATE: float = 2.15
const MAX_YAW_RATE: float = 1.75
const MAX_ROLL_RATE: float = 2.95
const AUTO_BANK_FACTOR: float = 0.28
const ANGULAR_RESPONSE: float = 24.0

const VELOCITY_GRIP_CRUISE: float = 12.5
const VELOCITY_GRIP_BOOST: float = 15.0

const BARREL_ROLL_DURATION: float = 0.50
const BARREL_ROLL_COOLDOWN: float = 0.25
const BARREL_DODGE_SPEED: float = 36.0

# Precision Repulsorlift / VTOL Landing Mode constants
const REPULSOR_MAX_FWD_SPEED: float = 34.0
const REPULSOR_MAX_REV_SPEED: float = -10.0
const REPULSOR_ACCEL: float = 24.0
const REPULSOR_HOVER_DEADBAND: float = 10.5
const REPULSOR_HOVER_DAMP: float = 4.2
const REPULSOR_CRUISE_DRAG: float = 0.35
const REPULSOR_STRAFE_SPEED: float = 18.0
const REPULSOR_ASCEND_SPEED: float = 11.5
const REPULSOR_DESCEND_SPEED: float = 9.5
const REPULSOR_VELOCITY_GRIP: float = 7.5
const REPULSOR_ANGULAR_SCALE: float = 0.68
const REPULSOR_LEVEL_ASSIST_RATE: float = 1.6
const LANDING_TOUCHDOWN_TOLERANCE: float = 0.25
const LANDING_MAX_SPEED: float = 16.0
const LANDING_MAX_TILT_DEG: float = 26.0
const NO_GEAR_FLOOR_CLEARANCE: float = 2.6
const TAKEOFF_HOLD_DURATION: float = 0.25
const TAKEOFF_SURGE_SPEED: float = 10.0
const TAKEOFF_GRACE_DURATION: float = 0.45

var _ship: Node3D = null
var _active: bool = false
var _mouse_captured: bool = false

var _velocity: Vector3 = Vector3.ZERO
var _angular_vel: Vector3 = Vector3.ZERO
var _throttle: float = INITIAL_THROTTLE
var _seeking_sweet_spot: bool = false

var _boost_energy: float = BOOST_MAX_ENERGY
var _boost_recharge_timer: float = 0.0
var _boost_depleted_lock: bool = false
var _is_boosting: bool = false

# Bounded virtual stick in unit circle (-1..1)
var _stick_vec: Vector2 = Vector2.ZERO
var _mouse_idle_timer: float = 0.0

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
var _pending_gear_toggle: bool = false
var _pending_exit_ship: bool = false

var _barrel_rolling: bool = false
var _barrel_roll_elapsed: float = 0.0
var _barrel_roll_prev_angle: float = 0.0
var _barrel_roll_dir: float = 1.0
var _barrel_roll_alt: float = 1.0
var _barrel_roll_cooldown_timer: float = 0.0
var _barrel_dodge_axis: Vector3 = Vector3.RIGHT

# Landing Gear, Repulsorlift & Station Hangar state
var _gear_deployed: bool = false
var _is_landed: bool = false
var _repulsor_fwd_speed: float = 0.0
var _takeoff_hold_timer: float = 0.0
var _takeoff_grace_timer: float = 0.0
var _station_info: Dictionary = {}
var _landed_target_pos: Vector3 = Vector3.ZERO
var _landed_target_basis: Basis = Basis.IDENTITY


func setup(ship: Node3D) -> void:
	_ship = ship
	_throttle = INITIAL_THROTTLE
	_seeking_sweet_spot = false
	_boost_energy = BOOST_MAX_ENERGY
	_boost_recharge_timer = 0.0
	_boost_depleted_lock = false
	_is_boosting = false
	_angular_vel = Vector3.ZERO
	_stick_vec = Vector2.ZERO
	_mouse_idle_timer = 0.0
	_barrel_rolling = false
	_barrel_roll_elapsed = 0.0
	_barrel_roll_prev_angle = 0.0
	_barrel_roll_cooldown_timer = 0.0
	_gear_deployed = false
	_is_landed = false
	_repulsor_fwd_speed = 0.0
	_takeoff_hold_timer = 0.0
	_takeoff_grace_timer = 0.0
	_station_info = {}
	_clear_pending_triggers()

	if is_instance_valid(_ship):
		var forward: Vector3 = -_ship.global_transform.basis.z.normalized()
		_velocity = forward * (CRUISE_SPEED * _throttle)
		_landed_target_pos = _ship.global_position
		_landed_target_basis = _ship.global_transform.basis.orthonormalized()
	else:
		_velocity = Vector3.ZERO


func set_station_context(station_info: Dictionary) -> void:
	_station_info = station_info


func set_landed_state(landed: bool, gear_deployed: bool) -> void:
	_is_landed = landed
	_gear_deployed = gear_deployed
	_takeoff_hold_timer = 0.0
	_takeoff_grace_timer = 0.0
	if _is_landed:
		_velocity = Vector3.ZERO
		_angular_vel = Vector3.ZERO
		_throttle = 0.0
		_repulsor_fwd_speed = 0.0
		_is_boosting = false
		_barrel_rolling = false
		_seeking_sweet_spot = false
		_stick_vec = Vector2.ZERO
		if is_instance_valid(_ship):
			_landed_target_pos = _ship.global_position
			_landed_target_basis = _ship.global_transform.basis.orthonormalized()
	elif _gear_deployed:
		_is_boosting = false
		_barrel_rolling = false
		if is_instance_valid(_ship):
			var fwd: Vector3 = -_ship.global_transform.basis.z.normalized()
			_repulsor_fwd_speed = clampf(_velocity.dot(fwd), REPULSOR_MAX_REV_SPEED, REPULSOR_MAX_FWD_SPEED)
		else:
			_repulsor_fwd_speed = 0.0


func is_landed() -> bool:
	return _is_landed


func is_gear_deployed() -> bool:
	return _gear_deployed


func set_active(enabled: bool) -> void:
	_active = enabled
	if _active:
		_capture_mouse(true)
	else:
		_capture_mouse(false)
		_mouse_left_held = false
		_is_boosting = false
		_stick_vec = Vector2.ZERO
		_clear_pending_triggers()


func _capture_mouse(capture: bool) -> void:
	_mouse_captured = capture
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE


func is_mouse_captured() -> bool:
	return _mouse_captured


func handle_input_event(event: InputEvent, _viewport_size: Vector2) -> void:
	if not _active or event == null:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not _mouse_captured:
			_capture_mouse(true)
			_stick_vec = Vector2.ZERO
			return
		if not _mouse_captured:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_left_held = mb.pressed
			if mb.pressed and not _gear_deployed and not _is_landed:
				_pending_fire_tap = true
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_pending_cloak_toggle = true
		return

	if event is InputEventMouseMotion:
		if not _mouse_captured:
			return
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		_stick_vec += motion.relative * STICK_SENSITIVITY
		if _stick_vec.length_squared() > 1.0:
			_stick_vec = _stick_vec.normalized()
		_mouse_idle_timer = 0.0
		return

	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if not key_ev.pressed or key_ev.echo:
			return

		if key_ev.keycode == KEY_ESCAPE:
			_capture_mouse(not _mouse_captured)
			_stick_vec = Vector2.ZERO
			_mouse_left_held = false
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
				if not _gear_deployed and not _is_landed:
					_pending_barrel_roll = true
			KEY_SPACE:
				if not _gear_deployed and not _is_landed:
					_pending_fire_tap = true
			KEY_X:
				_seeking_sweet_spot = true
			KEY_G:
				_pending_gear_toggle = true
			KEY_E:
				if _is_landed:
					_pending_exit_ship = true
			KEY_TAB:
				_stick_vec = Vector2.ZERO


func update_flight(delta: float, _viewport_size: Vector2) -> Dictionary:
	var cloak_toggled: bool = _pending_cloak_toggle
	var camera_toggle_3p: bool = _pending_camera_toggle_3p
	var camera_cycled: bool = _pending_camera_cycle
	var fire_mode_changed: int = _pending_fire_mode
	var reset_targets: bool = _pending_reset_targets
	var toggle_help: bool = _pending_toggle_help
	var toggle_mute: bool = _pending_toggle_mute
	var wants_barrel_roll: bool = _pending_barrel_roll
	var fire_tap: bool = _pending_fire_tap
	var wants_gear_toggle: bool = _pending_gear_toggle
	var wants_exit_ship: bool = _pending_exit_ship
	_clear_pending_triggers()

	var in_hangar: bool = bool(_station_info.get("in_hangar", false))
	var pad_up: Vector3 = _get_pad_up()

	if not _active or not is_instance_valid(_ship) or delta <= 0.0:
		var inactive_att: Vector2 = _compute_attitude_deg(_ship.global_transform.basis, pad_up) if is_instance_valid(_ship) else Vector2.ZERO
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
			"aim_ndc": _stick_vec,
			"firing": false,
			"cloak_toggled": false,
			"camera_toggle_3p": false,
			"camera_cycled": false,
			"fire_mode_changed": -1,
			"reset_targets": false,
			"toggle_help": false,
			"toggle_mute": false,
			"barrel_rolling": false,
			"mouse_captured": _mouse_captured,
			"gear_deployed": _gear_deployed,
			"gear_toggled": false,
			"is_landed": _is_landed,
			"touchdown_now": false,
			"takeoff_now": false,
			"exit_ship_requested": false,
			"vertical_speed": _velocity.dot(pad_up),
			"pitch_deg": inactive_att.x,
			"roll_deg": inactive_att.y,
		}

	var gear_toggled: bool = false
	var touchdown_now: bool = false
	var takeoff_now: bool = false
	var exit_ship_requested: bool = false

	# 0. Parked / Mag-Locked on Hangar Pad State
	if _is_landed:
		_is_boosting = false
		_barrel_rolling = false
		_angular_vel = Vector3.ZERO
		_velocity = Vector3.ZERO
		_throttle = 0.0
		_repulsor_fwd_speed = 0.0

		# Recharge boost smoothly while parked
		if _boost_recharge_timer > 0.0:
			_boost_recharge_timer = maxf(0.0, _boost_recharge_timer - delta)
		else:
			_boost_energy = minf(BOOST_MAX_ENERGY, _boost_energy + BOOST_RECHARGE_RATE * delta)
		if _boost_depleted_lock and _boost_energy >= BOOST_MIN_REENGAGE:
			_boost_depleted_lock = false

		# Smooth hydraulic settle onto mag-locked pad transform (zero drift)
		var pos_alpha: float = 1.0 - exp(-14.0 * delta)
		var rot_alpha: float = 1.0 - exp(-12.0 * delta)
		_ship.global_position = _ship.global_position.lerp(_landed_target_pos, pos_alpha)
		if _ship.global_position.distance_squared_to(_landed_target_pos) < 0.00002:
			_ship.global_position = _landed_target_pos
		var cur_q: Quaternion = _ship.global_transform.basis.orthonormalized().get_rotation_quaternion()
		var tgt_q: Quaternion = _landed_target_basis.orthonormalized().get_rotation_quaternion()
		_ship.global_transform.basis = Basis(cur_q.slerp(tgt_q, rot_alpha)).orthonormalized()

		# Takeoff trigger: hold Space or W for 0.25s, OR tap G
		var holding_takeoff: bool = Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_W)
		if holding_takeoff:
			_takeoff_hold_timer += delta
		else:
			_takeoff_hold_timer = maxf(0.0, _takeoff_hold_timer - delta * 2.5)

		if wants_gear_toggle or _takeoff_hold_timer >= TAKEOFF_HOLD_DURATION:
			_is_landed = false
			_gear_deployed = true
			_takeoff_hold_timer = 0.0
			_takeoff_grace_timer = TAKEOFF_GRACE_DURATION
			_stick_vec = Vector2.ZERO
			_repulsor_fwd_speed = 0.0
			_throttle = 0.0
			_velocity = pad_up * TAKEOFF_SURGE_SPEED
			_ship.global_position += pad_up * 0.12
			takeoff_now = true
		else:
			exit_ship_requested = wants_exit_ship

		var landed_att: Vector2 = _compute_attitude_deg(_ship.global_transform.basis, pad_up)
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
			"aim_ndc": _stick_vec,
			"firing": false,
			"cloak_toggled": cloak_toggled,
			"camera_toggle_3p": camera_toggle_3p,
			"camera_cycled": camera_cycled,
			"fire_mode_changed": fire_mode_changed,
			"reset_targets": reset_targets,
			"toggle_help": toggle_help,
			"toggle_mute": toggle_mute,
			"barrel_rolling": false,
			"mouse_captured": _mouse_captured,
			"gear_deployed": _gear_deployed,
			"gear_toggled": false,
			"is_landed": _is_landed,
			"touchdown_now": false,
			"takeoff_now": takeoff_now,
			"exit_ship_requested": exit_ship_requested,
			"vertical_speed": _velocity.dot(pad_up),
			"pitch_deg": landed_att.x,
			"roll_deg": landed_att.y,
		}

	# Advance post-takeoff grace timer so ship doesn't re-latch on lift-off frames
	if _takeoff_grace_timer > 0.0:
		_takeoff_grace_timer = maxf(0.0, _takeoff_grace_timer - delta)

	# Handle Landing Gear Toggle (G) in flight
	if wants_gear_toggle:
		_gear_deployed = not _gear_deployed
		gear_toggled = true
		var cur_fwd: Vector3 = -_ship.global_transform.basis.z.normalized()
		var cur_fwd_speed: float = _velocity.dot(cur_fwd)
		if _gear_deployed:
			_is_boosting = false
			_barrel_rolling = false
			_seeking_sweet_spot = false
			_repulsor_fwd_speed = clampf(cur_fwd_speed, REPULSOR_MAX_REV_SPEED, REPULSOR_MAX_FWD_SPEED)
			_throttle = clampf(maxf(_repulsor_fwd_speed, 0.0) / CRUISE_SPEED, MIN_THROTTLE, MAX_THROTTLE)
		else:
			_seeking_sweet_spot = false
			_throttle = clampf(cur_fwd_speed / CRUISE_SPEED, MIN_THROTTLE, MAX_THROTTLE)

	# 1. Smart Dual-Zone Virtual-Stick Stabilization (Squadrons-style crisp aiming)
	_mouse_idle_timer += delta
	if _mouse_idle_timer > STICK_IDLE_DELAY and _stick_vec.length_squared() > 0.0:
		var mag: float = _stick_vec.length()
		if mag < STICK_PRECISION_RADIUS:
			# Rapidly stabilize to zero so nose freezes rock-steady on target
			_stick_vec = _stick_vec * exp(-STICK_RECENTER_PRECISION * delta)
			if _stick_vec.length() < 0.025:
				_stick_vec = Vector2.ZERO
		else:
			# Gentle outer-rim decay so sustained hard turns hold smoothly
			var new_mag: float = maxf(0.0, mag - STICK_RECENTER_OUTER * delta)
			_stick_vec = _stick_vec.normalized() * new_mag

	# Radial deadzone + smooth precision power curve
	var stick_steer: Vector2 = _apply_radial_curve(_stick_vec)
	var mouse_yaw: float = stick_steer.x
	var mouse_pitch: float = -stick_steer.y

	var key_pitch: float = (1.0 if Input.is_key_pressed(KEY_UP) else 0.0) - (1.0 if Input.is_key_pressed(KEY_DOWN) else 0.0)
	var key_yaw: float = (1.0 if Input.is_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_key_pressed(KEY_LEFT) else 0.0)

	var pitch_input: float = clampf(mouse_pitch + key_pitch, -1.0, 1.0)
	var yaw_input: float = clampf(mouse_yaw + key_yaw, -1.0, 1.0)

	# 2. Manual Roll (A / D) + Subtle Coordinated Banking
	var manual_roll: float = (1.0 if Input.is_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) else 0.0)
	var manual_roll_active: bool = absf(manual_roll) > 0.01

	var throttle_up: bool = Input.is_key_pressed(KEY_W)
	var throttle_down: bool = Input.is_key_pressed(KEY_S)
	var agility_mult: float = 1.0
	var barrel_roll_delta_angle: float = 0.0
	var barrel_dodge_vel: Vector3 = Vector3.ZERO
	var target_vert_speed: float = 0.0

	if _gear_deployed:
		# Precision Repulsorlift / VTOL Landing Mode
		_is_boosting = false
		_barrel_rolling = false
		if _boost_recharge_timer > 0.0:
			_boost_recharge_timer = maxf(0.0, _boost_recharge_timer - delta)
		else:
			_boost_energy = minf(BOOST_MAX_ENERGY, _boost_energy + BOOST_RECHARGE_RATE * delta)
		if _boost_depleted_lock and _boost_energy >= BOOST_MIN_REENGAGE:
			_boost_depleted_lock = false

		if throttle_up or throttle_down:
			_seeking_sweet_spot = false
			var dir: float = (1.0 if throttle_up else 0.0) - (1.0 if throttle_down else 0.0)
			_repulsor_fwd_speed = clampf(
				_repulsor_fwd_speed + dir * REPULSOR_ACCEL * delta,
				REPULSOR_MAX_REV_SPEED,
				REPULSOR_MAX_FWD_SPEED
			)
		elif _seeking_sweet_spot:
			_repulsor_fwd_speed = move_toward(_repulsor_fwd_speed, 0.0, 32.0 * delta)
			if absf(_repulsor_fwd_speed) < 0.05:
				_repulsor_fwd_speed = 0.0
				_seeking_sweet_spot = false
		else:
			if absf(_repulsor_fwd_speed) <= REPULSOR_HOVER_DEADBAND:
				_repulsor_fwd_speed *= exp(-REPULSOR_HOVER_DAMP * delta)
				if absf(_repulsor_fwd_speed) < 0.12:
					_repulsor_fwd_speed = 0.0
			else:
				_repulsor_fwd_speed *= exp(-REPULSOR_CRUISE_DRAG * delta)

		_throttle = clampf(maxf(_repulsor_fwd_speed, 0.0) / CRUISE_SPEED, MIN_THROTTLE, MAX_THROTTLE)

		# Space = Repulsorlift Up (+11.5 m/s), Shift = Repulsorlift Descend (-9.5 m/s)
		if Input.is_key_pressed(KEY_SPACE):
			target_vert_speed += REPULSOR_ASCEND_SPEED
		if Input.is_key_pressed(KEY_SHIFT):
			target_vert_speed -= REPULSOR_DESCEND_SPEED

		agility_mult = REPULSOR_ANGULAR_SCALE
	else:
		# 3. Forward-Only Throttle (W accelerates, S slows to 0 m/s stop — NEVER reverse; X snaps to 50% agility sweet spot)
		if throttle_up or throttle_down:
			_seeking_sweet_spot = false
			var throttle_dir: float = (1.0 if throttle_up else 0.0) - (1.0 if throttle_down else 0.0)
			_throttle = clampf(_throttle + throttle_dir * THROTTLE_RATE * delta, MIN_THROTTLE, MAX_THROTTLE)
		elif _seeking_sweet_spot:
			_throttle = move_toward(_throttle, SWEET_SPOT_THROTTLE, SWEET_SPOT_RATE * delta)
			if is_equal_approx(_throttle, SWEET_SPOT_THROTTLE):
				_throttle = SWEET_SPOT_THROTTLE
				_seeking_sweet_spot = false

		# Classic Star Wars: Squadrons 50% throttle maneuverability sweet spot
		agility_mult = 1.24 - absf(_throttle - SWEET_SPOT_THROTTLE) * 0.56

		# 4. Twin-Ion Afterburner Boost (Shift)
		var boost_pressed: bool = Input.is_key_pressed(KEY_SHIFT)
		if boost_pressed:
			_seeking_sweet_spot = false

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

		if _barrel_rolling:
			_barrel_roll_elapsed += delta
			var u: float = clampf(_barrel_roll_elapsed / BARREL_ROLL_DURATION, 0.0, 1.0)
			var cumulative_angle: float = TAU * u - sin(TAU * u)
			var step_angle: float = cumulative_angle - _barrel_roll_prev_angle
			_barrel_roll_prev_angle = cumulative_angle
			barrel_roll_delta_angle = -_barrel_roll_dir * step_angle
			barrel_dodge_vel = _barrel_dodge_axis * (sin(PI * u) * BARREL_DODGE_SPEED)

			if u >= 1.0:
				_barrel_rolling = false
				_barrel_roll_cooldown_timer = BARREL_ROLL_COOLDOWN

	# 6. Razor-Sharp Angular Velocity & Gimbal-Lock-Free Local Basis Rotations
	var target_pitch_rate: float = pitch_input * MAX_PITCH_RATE * agility_mult
	var target_yaw_rate: float = -yaw_input * MAX_YAW_RATE * agility_mult
	var target_roll_rate: float = 0.0
	var reported_roll_input: float = 0.0

	if manual_roll_active:
		target_roll_rate = -manual_roll * MAX_ROLL_RATE * (REPULSOR_ANGULAR_SCALE if _gear_deployed else 1.0)
		reported_roll_input = manual_roll
	elif not _gear_deployed:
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

	# Subtle Horizon Level-Assist inside hangar when landing gear is deployed
	if in_hangar and _gear_deployed:
		var cur_basis: Basis = _ship.global_transform.basis.orthonormalized()
		var cur_att_rad: Vector2 = _compute_attitude_rad(cur_basis, pad_up)
		if absf(pitch_input) < 0.24:
			var pitch_assist_weight: float = 1.0 - (absf(pitch_input) / 0.24)
			pitch_step += (-cur_att_rad.x) * REPULSOR_LEVEL_ASSIST_RATE * pitch_assist_weight * delta
		if not manual_roll_active:
			roll_step += cur_att_rad.y * REPULSOR_LEVEL_ASSIST_RATE * delta

	if absf(yaw_step) > 0.000001:
		_ship.rotate_object_local(Vector3.UP, yaw_step)
	if absf(pitch_step) > 0.000001:
		_ship.rotate_object_local(Vector3.RIGHT, pitch_step)
	if absf(roll_step) > 0.000001:
		_ship.rotate_object_local(Vector3.BACK, roll_step)

	_ship.basis = _ship.basis.orthonormalized()

	# 7. Lateral Micro-Thruster Strafe (Q / E) & Flight / Repulsorlift Velocity Integration
	var strafe_input: float = (1.0 if Input.is_key_pressed(KEY_E) else 0.0) - (1.0 if Input.is_key_pressed(KEY_Q) else 0.0)
	var ship_basis: Basis = _ship.global_transform.basis
	var forward_dir: Vector3 = -ship_basis.z
	var right_dir: Vector3 = ship_basis.x

	var start_pos: Vector3 = _ship.global_position

	if _gear_deployed:
		var target_repulsor_vel: Vector3 = (
			(forward_dir * _repulsor_fwd_speed)
			+ (right_dir * (strafe_input * REPULSOR_STRAFE_SPEED))
			+ (pad_up * target_vert_speed)
		)
		var repulsor_alpha: float = 1.0 - exp(-REPULSOR_VELOCITY_GRIP * delta)
		_velocity = _velocity.lerp(target_repulsor_vel, repulsor_alpha)
	else:
		var target_forward_speed: float = BOOST_SPEED if _is_boosting else (_throttle * CRUISE_SPEED)
		var target_velocity: Vector3 = (forward_dir * target_forward_speed) + (right_dir * (strafe_input * STRAFE_SPEED)) + barrel_dodge_vel
		var grip_rate: float = VELOCITY_GRIP_BOOST if _is_boosting else VELOCITY_GRIP_CRUISE
		var vel_alpha: float = 1.0 - exp(-grip_rate * delta)
		_velocity = _velocity.lerp(target_velocity, vel_alpha)

	_ship.global_position += _velocity * delta

	# 7b. Hangar Deck Floor Safety Cushion & Smooth Physical Touchdown / Mag-Lock
	if in_hangar:
		var start_alt: float = _get_altitude_above_deck(start_pos)
		var alt_now: float = start_alt + (_ship.global_position - start_pos).dot(pad_up)
		var v_up: float = _velocity.dot(pad_up)
		var speed_now: float = _velocity.length()
		var ship_up: Vector3 = _ship.global_transform.basis.y.normalized()
		var tilt_deg: float = rad_to_deg(acos(clampf(ship_up.dot(pad_up), -1.0, 1.0)))

		if (
			_gear_deployed
			and _takeoff_grace_timer <= 0.0
			and alt_now <= (GameConfig.SHIP_GEAR_GROUND_OFFSET + LANDING_TOUCHDOWN_TOLERANCE)
			and speed_now < LANDING_MAX_SPEED
			and tilt_deg < LANDING_MAX_TILT_DEG
			and v_up <= 1.5
		):
			# Smooth Physical Touchdown & Magnetic Deck Lock
			_is_landed = true
			touchdown_now = true
			_landed_target_pos = _ship.global_position + pad_up * (GameConfig.SHIP_GEAR_GROUND_OFFSET - alt_now)
			if alt_now < GameConfig.SHIP_GEAR_GROUND_OFFSET:
				_ship.global_position = _landed_target_pos
			_landed_target_basis = _compute_leveled_basis(_ship.global_transform.basis, pad_up)
			_velocity = Vector3.ZERO
			_angular_vel = Vector3.ZERO
			_throttle = 0.0
			_repulsor_fwd_speed = 0.0
			_is_boosting = false
			_barrel_rolling = false
			_stick_vec = Vector2.ZERO
		else:
			# Prevent floor clipping with a tactile repulsor/skid bounce cushion
			var floor_clearance: float = GameConfig.SHIP_GEAR_GROUND_OFFSET if _gear_deployed else NO_GEAR_FLOOR_CLEARANCE
			if alt_now < floor_clearance:
				_ship.global_position += pad_up * (floor_clearance - alt_now)
				if v_up < 0.0:
					var bounce_up: float = clampf(-v_up * 0.45 + 2.2, 2.2, 9.5)
					var horiz_vel: Vector3 = _velocity - pad_up * v_up
					_velocity = horiz_vel * 0.85 + pad_up * bounce_up
					_repulsor_fwd_speed *= 0.75

	# 8. Continuous Firing Check (LMB or Space — safety-interlocked while gear is deployed or landed)
	var mouse_lmb_now: bool = _mouse_captured and _mouse_left_held and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_mouse_left_held = false
	var firing: bool = false
	if not _gear_deployed and not _is_landed:
		firing = mouse_lmb_now or fire_tap or Input.is_key_pressed(KEY_SPACE)

	var final_att: Vector2 = _compute_attitude_deg(_ship.global_transform.basis, pad_up)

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
		"aim_ndc": _stick_vec,
		"firing": firing,
		"cloak_toggled": cloak_toggled,
		"camera_toggle_3p": camera_toggle_3p,
		"camera_cycled": camera_cycled,
		"fire_mode_changed": fire_mode_changed,
		"reset_targets": reset_targets,
		"toggle_help": toggle_help,
		"toggle_mute": toggle_mute,
		"barrel_rolling": _barrel_rolling,
		"mouse_captured": _mouse_captured,
		"gear_deployed": _gear_deployed,
		"gear_toggled": gear_toggled,
		"is_landed": _is_landed,
		"touchdown_now": touchdown_now,
		"takeoff_now": takeoff_now,
		"exit_ship_requested": exit_ship_requested,
		"vertical_speed": _velocity.dot(pad_up),
		"pitch_deg": final_att.x,
		"roll_deg": final_att.y,
	}


func _get_pad_up() -> Vector3:
	var raw: Variant = _station_info.get("pad_up", Vector3.UP)
	if raw is Vector3:
		var v: Vector3 = raw as Vector3
		if v.length_squared() > 0.0001:
			return v.normalized()
	return Vector3.UP


func _get_altitude_above_deck(ship_pos: Vector3) -> float:
	if _station_info.has("altitude_above_deck"):
		return float(_station_info["altitude_above_deck"])
	var deck_y: float = GameConfig.STATION_POS.y + GameConfig.HANGAR_DECK_LOCAL_Y
	if _station_info.has("deck_y"):
		deck_y = float(_station_info["deck_y"])
	elif _station_info.has("deck_world_y"):
		deck_y = float(_station_info["deck_world_y"])
	elif _station_info.has("pad_world_pos") and _station_info["pad_world_pos"] is Vector3:
		deck_y = (_station_info["pad_world_pos"] as Vector3).y
	return ship_pos.y - deck_y


func _compute_attitude_rad(ship_basis: Basis, pad_up: Vector3) -> Vector2:
	var b: Basis = ship_basis.orthonormalized()
	var ship_fwd: Vector3 = -b.z
	var ship_right: Vector3 = b.x
	var ship_up: Vector3 = b.y
	var pitch_rad: float = asin(clampf(ship_fwd.dot(pad_up), -1.0, 1.0))
	var roll_rad: float = atan2(-ship_right.dot(pad_up), ship_up.dot(pad_up))
	return Vector2(pitch_rad, roll_rad)


func _compute_attitude_deg(ship_basis: Basis, pad_up: Vector3) -> Vector2:
	var rad: Vector2 = _compute_attitude_rad(ship_basis, pad_up)
	return Vector2(rad_to_deg(rad.x), rad_to_deg(rad.y))


func _compute_leveled_basis(current_basis: Basis, pad_up: Vector3) -> Basis:
	var up_n: Vector3 = pad_up.normalized() if pad_up.length_squared() > 0.0001 else Vector3.UP
	var fwd: Vector3 = -current_basis.z
	var flat_fwd: Vector3 = fwd - up_n * fwd.dot(up_n)
	if flat_fwd.length_squared() < 0.0001:
		flat_fwd = Vector3.FORWARD
		if absf(flat_fwd.dot(up_n)) > 0.99:
			flat_fwd = Vector3.RIGHT
		flat_fwd = (flat_fwd - up_n * flat_fwd.dot(up_n)).normalized()
	else:
		flat_fwd = flat_fwd.normalized()
	return Basis.looking_at(flat_fwd, up_n).orthonormalized()


func _apply_radial_curve(v: Vector2) -> Vector2:
	var mag: float = v.length()
	if mag <= STICK_DEADZONE:
		return Vector2.ZERO
	var norm: float = clampf((mag - STICK_DEADZONE) / (1.0 - STICK_DEADZONE), 0.0, 1.0)
	var curved: float = pow(norm, STICK_CURVE_EXPONENT)
	return (v / mag) * curved


func _start_barrel_roll(manual_roll: float, yaw_input: float) -> void:
	_barrel_rolling = true
	_barrel_roll_elapsed = 0.0
	_barrel_roll_prev_angle = 0.0
	if absf(manual_roll) > 0.1:
		_barrel_roll_dir = signf(manual_roll)
	elif absf(yaw_input) > 0.15:
		_barrel_roll_dir = signf(yaw_input)
	else:
		_barrel_roll_dir = _barrel_roll_alt
		_barrel_roll_alt = -_barrel_roll_alt
	_barrel_dodge_axis = (_ship.global_transform.basis.x * _barrel_roll_dir).normalized()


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
	_pending_gear_toggle = false
	_pending_exit_ship = false
