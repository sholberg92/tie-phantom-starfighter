class_name CameraRig
extends Node3D

## Multi-mode Star Wars space fighter camera rig for the TIE Phantom.
## Supports:
##   - COCKPIT: Anchored at verified interior eye point with G-force head inertia,
##     boost FOV/pullback, look-into-turn rotation, and zero near-clipping.
##   - CHASE: Spring-damped cinematic 3rd-person follow cam with boost pullback
##     and look-ahead banking.
##   - ORBIT: Showcase orbit camera with slow auto-orbit, mouse drag, and scroll zoom.

const BASE_FOV: float = 72.0
const COCKPIT_BOOST_FOV: float = 92.0
const CHASE_BOOST_FOV: float = 82.0
const CAMERA_NEAR: float = 0.05
const CAMERA_FAR: float = 9000.0

const COCKPIT_BOOST_PULLBACK: float = 0.032
const COCKPIT_MAX_LATERAL_SHIFT: float = 0.016
const COCKPIT_MAX_VERTICAL_SHIFT: float = 0.012
const COCKPIT_LOOK_YAW_MAX: float = 0.018
const COCKPIT_LOOK_PITCH_MAX: float = 0.012
const COCKPIT_LOOK_ROLL_MAX: float = 0.020
const COCKPIT_PARKED_YAW_MAX: float = 22.0 * PI / 180.0
const COCKPIT_PARKED_PITCH_MAX: float = 12.0 * PI / 180.0

const CHASE_BASE_OFFSET: Vector3 = Vector3(0.0, 3.3, 14.8)
const CHASE_BOOST_Z: float = 17.6
const CHASE_LOOK_AHEAD_DIST: float = 65.0
const CHASE_POS_STIFFNESS: float = 18.0
const CHASE_POS_STIFFNESS_BOOST: float = 22.0
const CHASE_ROT_STIFFNESS: float = 16.0
const CHASE_UP_STIFFNESS: float = 8.5

const ORBIT_DEFAULT_DISTANCE: float = 16.5
const ORBIT_MIN_DISTANCE: float = 8.0
const ORBIT_MAX_DISTANCE: float = 34.0
const ORBIT_ZOOM_STEP: float = 1.6
const ORBIT_AUTO_SPEED: float = 0.28
const ORBIT_DRAG_SENSITIVITY: float = 0.0055
const ORBIT_AUTO_RESUME_DELAY: float = 3.0
const ORBIT_PITCH_MIN: float = -1.25
const ORBIT_PITCH_MAX: float = 1.25

const SHAKE_DECAY: float = 2.6

var _ship: Node3D = null
var _camera: Camera3D = null
var _mode: int = GameConfig.CameraMode.COCKPIT

# Cockpit spring state
var _head_offset: Vector3 = Vector3.ZERO
var _head_rot: Vector3 = Vector3.ZERO

# Chase spring state
var _chase_world_pos: Vector3 = Vector3.ZERO
var _chase_quat: Quaternion = Quaternion.IDENTITY
var _chase_up: Vector3 = Vector3.UP
var _chase_initialized: bool = false

# Orbit state
var _orbit_yaw: float = 2.35
var _orbit_pitch: float = 0.22
var _orbit_target_yaw: float = 2.35
var _orbit_target_pitch: float = 0.22
var _orbit_distance: float = ORBIT_DEFAULT_DISTANCE
var _orbit_target_distance: float = ORBIT_DEFAULT_DISTANCE
var _orbit_mmb_dragging: bool = false
var _orbit_free_drag: bool = false
var _orbit_manual_pause_timer: float = 0.0

# Shake & feedback state
var _shake_trauma: float = 0.0
var _shake_time: float = 0.0
var _prev_cloak_amount: float = 0.0
var _current_fov: float = GameConfig.COCKPIT_BASE_FOV


func _init() -> void:
	_ensure_camera()


func _ready() -> void:
	_ensure_camera()


func setup(ship: Node3D) -> void:
	_ship = ship
	_ensure_camera()
	_head_offset = Vector3.ZERO
	_head_rot = Vector3.ZERO
	var init_fov: float = GameConfig.COCKPIT_BASE_FOV if _mode == GameConfig.CameraMode.COCKPIT else BASE_FOV
	_current_fov = init_fov
	_camera.fov = init_fov
	_shake_trauma = 0.0
	_prev_cloak_amount = 0.0
	_orbit_mmb_dragging = false
	_orbit_free_drag = false
	_snap_to_current_mode()


func set_mode(mode: int) -> void:
	var clamped_mode: int = clampi(mode, GameConfig.CameraMode.COCKPIT, GameConfig.CameraMode.ORBIT)
	if clamped_mode == _mode and _chase_initialized:
		return
	_mode = clamped_mode
	if _mode != GameConfig.CameraMode.ORBIT:
		_orbit_mmb_dragging = false
		_orbit_free_drag = false
	_snap_to_current_mode()


func get_mode() -> int:
	return _mode


func get_camera() -> Camera3D:
	_ensure_camera()
	return _camera


func set_camera_active(enabled: bool) -> void:
	_ensure_camera()
	_camera.current = enabled


func handle_orbit_input(event: InputEvent) -> void:
	if _mode != GameConfig.CameraMode.ORBIT or event == null:
		return

	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			if key_ev.keycode == KEY_ESCAPE or key_ev.keycode == KEY_TAB:
				_orbit_free_drag = not _orbit_free_drag
				if _orbit_free_drag:
					_orbit_manual_pause_timer = ORBIT_AUTO_RESUME_DELAY
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_orbit_mmb_dragging = mb.pressed
			if mb.pressed:
				_orbit_manual_pause_timer = ORBIT_AUTO_RESUME_DELAY
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_orbit_target_distance = clampf(_orbit_target_distance - ORBIT_ZOOM_STEP, ORBIT_MIN_DISTANCE, ORBIT_MAX_DISTANCE)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_orbit_target_distance = clampf(_orbit_target_distance + ORBIT_ZOOM_STEP, ORBIT_MIN_DISTANCE, ORBIT_MAX_DISTANCE)
		return

	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if _orbit_mmb_dragging or _orbit_free_drag:
			_orbit_target_yaw -= motion.relative.x * ORBIT_DRAG_SENSITIVITY
			_orbit_target_pitch = clampf(
				_orbit_target_pitch + motion.relative.y * ORBIT_DRAG_SENSITIVITY,
				ORBIT_PITCH_MIN,
				ORBIT_PITCH_MAX
			)
			_orbit_manual_pause_timer = ORBIT_AUTO_RESUME_DELAY


func add_shake(amount: float) -> void:
	_shake_trauma = clampf(_shake_trauma + maxf(amount, 0.0), 0.0, 1.0)


func update_camera(delta: float, flight_state: Dictionary, fire_flash: float, cloak_amount: float) -> void:
	_ensure_camera()
	if not is_instance_valid(_ship) or delta <= 0.0:
		return

	var is_boosting: bool = bool(flight_state.get("is_boosting", false))
	var throttle: float = float(flight_state.get("throttle", 0.42))
	var pitch_in: float = float(flight_state.get("pitch_input", 0.0))
	var yaw_in: float = float(flight_state.get("yaw_input", 0.0))
	var roll_in: float = float(flight_state.get("roll_input", 0.0))
	var barrel_rolling: bool = bool(flight_state.get("barrel_rolling", false))
	var is_landed: bool = bool(flight_state.get("is_landed", false))
	var aim_ndc_raw: Variant = flight_state.get("aim_ndc", Vector2.ZERO)
	var aim_ndc: Vector2 = aim_ndc_raw as Vector2 if aim_ndc_raw is Vector2 else Vector2.ZERO

	# Advance trauma & procedural micro-shake
	_shake_time += delta
	_shake_trauma = maxf(0.0, _shake_trauma - SHAKE_DECAY * delta)

	var cloak_rate: float = absf(cloak_amount - _prev_cloak_amount) / delta
	_prev_cloak_amount = cloak_amount
	var cloak_shimmer_shake: float = clampf(cloak_rate * 0.12, 0.0, 0.25)

	var boost_rumble: float = 0.16 if is_boosting else 0.0
	var fire_recoil: float = clampf(fire_flash, 0.0, 1.0) * 0.22
	var total_shake: float = clampf((_shake_trauma * _shake_trauma) + boost_rumble + fire_recoil + cloak_shimmer_shake, 0.0, 1.0)

	match _mode:
		GameConfig.CameraMode.COCKPIT:
			_update_cockpit_camera(delta, is_boosting, throttle, pitch_in, yaw_in, roll_in, fire_flash, total_shake, is_landed, aim_ndc)
		GameConfig.CameraMode.CHASE:
			_update_chase_camera(delta, is_boosting, pitch_in, yaw_in, roll_in, barrel_rolling, total_shake)
		GameConfig.CameraMode.ORBIT:
			_update_orbit_camera(delta, is_boosting, total_shake)


func _ensure_camera() -> void:
	if is_instance_valid(_camera):
		return
	_camera = Camera3D.new()
	_camera.name = "MainCamera"
	_camera.fov = GameConfig.COCKPIT_BASE_FOV if _mode == GameConfig.CameraMode.COCKPIT else BASE_FOV
	_camera.near = CAMERA_NEAR
	_camera.far = CAMERA_FAR
	_camera.top_level = true
	_camera.current = true
	add_child(_camera)


func _snap_to_current_mode() -> void:
	if not is_instance_valid(_ship) or not is_instance_valid(_camera):
		return

	var ship_xform: Transform3D = _ship.global_transform
	match _mode:
		GameConfig.CameraMode.COCKPIT:
			_head_offset = Vector3.ZERO
			_head_rot = Vector3.ZERO
			_current_fov = GameConfig.COCKPIT_BASE_FOV
			_camera.fov = _current_fov
			_camera.transform = ship_xform * Transform3D(Basis.IDENTITY, GameConfig.COCKPIT_EYE_LOCAL)
		GameConfig.CameraMode.CHASE:
			var ship_basis: Basis = ship_xform.basis.orthonormalized()
			_chase_world_pos = ship_xform.origin + ship_basis * CHASE_BASE_OFFSET
			_chase_up = ship_basis.y
			var look_target: Vector3 = ship_xform.origin + (-ship_basis.z * CHASE_LOOK_AHEAD_DIST) + (ship_basis.y * 1.1)
			var look_basis: Basis = _safe_looking_at(look_target - _chase_world_pos, _chase_up, ship_basis)
			_chase_quat = look_basis.get_rotation_quaternion()
			_chase_initialized = true
			_current_fov = BASE_FOV
			_camera.fov = _current_fov
			_camera.transform = Transform3D(Basis(_chase_quat), _chase_world_pos)
		GameConfig.CameraMode.ORBIT:
			_orbit_yaw = _orbit_target_yaw
			_orbit_pitch = _orbit_target_pitch
			_orbit_distance = _orbit_target_distance
			_current_fov = BASE_FOV
			_camera.fov = _current_fov
			var orbit_xform: Transform3D = _compute_orbit_transform()
			_camera.transform = orbit_xform


func _update_cockpit_camera(
	delta: float,
	is_boosting: bool,
	throttle: float,
	pitch_in: float,
	yaw_in: float,
	roll_in: float,
	fire_flash: float,
	total_shake: float,
	is_landed: bool,
	aim_ndc: Vector2
) -> void:
	var target_offset: Vector3 = Vector3.ZERO
	var target_rot: Vector3 = Vector3.ZERO

	if is_landed:
		# Free seated head-look inside the parked cockpit (±22 deg yaw, ±12 deg pitch)
		target_rot = Vector3(
			clampf(-aim_ndc.y, -1.0, 1.0) * COCKPIT_PARKED_PITCH_MAX,
			clampf(-aim_ndc.x, -1.0, 1.0) * COCKPIT_PARKED_YAW_MAX,
			0.0
		)
	else:
		# Clamped G-force head inertia in ship local space so it never clips cockpit walls
		target_offset = Vector3(
			clampf(-yaw_in * 0.022 - roll_in * 0.012, -COCKPIT_MAX_LATERAL_SHIFT, COCKPIT_MAX_LATERAL_SHIFT),
			clampf(-pitch_in * 0.018, -COCKPIT_MAX_VERTICAL_SHIFT, COCKPIT_MAX_VERTICAL_SHIFT),
			(COCKPIT_BOOST_PULLBACK if is_boosting else 0.0) + clampf(fire_flash, 0.0, 1.0) * 0.014
		)

		# Subtle intuitive look-into-turn head rotation
		target_rot = Vector3(
			clampf(pitch_in * COCKPIT_LOOK_PITCH_MAX, -COCKPIT_LOOK_PITCH_MAX, COCKPIT_LOOK_PITCH_MAX),
			clampf(-yaw_in * COCKPIT_LOOK_YAW_MAX, -COCKPIT_LOOK_YAW_MAX, COCKPIT_LOOK_YAW_MAX),
			clampf(-roll_in * COCKPIT_LOOK_ROLL_MAX, -COCKPIT_LOOK_ROLL_MAX, COCKPIT_LOOK_ROLL_MAX)
		)

	var spring_alpha: float = 1.0 - exp(-9.5 * delta)
	_head_offset = _head_offset.lerp(target_offset, spring_alpha)
	_head_rot = _head_rot.lerp(target_rot, spring_alpha)

	var shake_pos: Vector3 = _sample_shake_vector(total_shake, 0.013, 38.0)
	var shake_rot: Vector3 = _sample_shake_vector(total_shake, 0.011, 47.0)

	var local_pos: Vector3 = GameConfig.COCKPIT_EYE_LOCAL + _head_offset + shake_pos
	var local_basis: Basis = Basis.from_euler(_head_rot + shake_rot, EULER_ORDER_YXZ)

	# Anchored directly to ship transform (no world lag) for zero clipping at 205 m/s
	var world_xform: Transform3D = _ship.global_transform * Transform3D(local_basis, local_pos)
	world_xform.basis = world_xform.basis.orthonormalized()
	_camera.transform = world_xform

	var target_fov: float = GameConfig.COCKPIT_BASE_FOV
	if not is_landed:
		target_fov = COCKPIT_BOOST_FOV if is_boosting else (GameConfig.COCKPIT_BASE_FOV + clampf(throttle - 0.42, -0.5, 0.6) * 3.0)
	_current_fov = lerpf(_current_fov, target_fov, 1.0 - exp(-7.5 * delta))
	_camera.fov = _current_fov


func _update_chase_camera(
	delta: float,
	is_boosting: bool,
	pitch_in: float,
	yaw_in: float,
	roll_in: float,
	barrel_rolling: bool,
	total_shake: float
) -> void:
	if not _chase_initialized:
		_snap_to_current_mode()

	var ship_xform: Transform3D = _ship.global_transform
	var ship_basis: Basis = ship_xform.basis.orthonormalized()
	var ship_forward: Vector3 = -ship_basis.z
	var ship_right: Vector3 = ship_basis.x
	var ship_up: Vector3 = ship_basis.y

	# Dynamic boost pullback + subtle tight framing offset (keeps 3rd-person aim razor steady)
	var desired_z: float = CHASE_BOOST_Z if is_boosting else CHASE_BASE_OFFSET.z
	var framing_offset := Vector3(
		-yaw_in * 0.65 - roll_in * 0.22,
		CHASE_BASE_OFFSET.y - pitch_in * 0.35,
		desired_z
	)
	var desired_pos: Vector3 = ship_xform.origin + ship_basis * framing_offset

	var pos_stiffness: float = CHASE_POS_STIFFNESS_BOOST if is_boosting else CHASE_POS_STIFFNESS
	_chase_world_pos = _chase_world_pos.lerp(desired_pos, 1.0 - exp(-pos_stiffness * delta))

	# Smoothly track ship up vector (slightly looser during barrel roll so ship spins dramatically in view)
	var up_stiffness: float = 1.4 if barrel_rolling else CHASE_UP_STIFFNESS
	var blended_up: Vector3 = _chase_up.lerp(ship_up, 1.0 - exp(-up_stiffness * delta))
	if blended_up.length_squared() > 0.0001:
		_chase_up = blended_up.normalized()
	else:
		_chase_up = ship_up

	# Look down the ship's boresight far ahead so crosshair stays locked to where lasers hit
	var look_target: Vector3 = ship_xform.origin + (ship_forward * CHASE_LOOK_AHEAD_DIST) + (ship_up * 0.9) + (ship_right * (yaw_in * 1.4)) + (ship_up * (pitch_in * 0.9))
	var target_basis: Basis = _safe_looking_at(look_target - _chase_world_pos, _chase_up, ship_basis)
	var target_quat: Quaternion = target_basis.get_rotation_quaternion()

	_chase_quat = _chase_quat.slerp(target_quat, 1.0 - exp(-CHASE_ROT_STIFFNESS * delta))

	var final_basis: Basis = Basis(_chase_quat).orthonormalized()
	var shake_pos: Vector3 = final_basis * _sample_shake_vector(total_shake, 0.32, 34.0)
	var shake_rot: Vector3 = _sample_shake_vector(total_shake, 0.016, 43.0)
	final_basis = (final_basis * Basis.from_euler(shake_rot, EULER_ORDER_YXZ)).orthonormalized()

	_camera.transform = Transform3D(final_basis, _chase_world_pos + shake_pos)

	var target_fov: float = CHASE_BOOST_FOV if is_boosting else BASE_FOV
	_current_fov = lerpf(_current_fov, target_fov, 1.0 - exp(-6.5 * delta))
	_camera.fov = _current_fov


func _update_orbit_camera(delta: float, is_boosting: bool, total_shake: float) -> void:
	if _orbit_mmb_dragging or _orbit_free_drag:
		_orbit_manual_pause_timer = ORBIT_AUTO_RESUME_DELAY
	elif _orbit_manual_pause_timer > 0.0:
		_orbit_manual_pause_timer = maxf(0.0, _orbit_manual_pause_timer - delta)
	else:
		_orbit_target_yaw += ORBIT_AUTO_SPEED * delta

	var smooth_alpha: float = 1.0 - exp(-9.0 * delta)
	_orbit_yaw = lerpf(_orbit_yaw, _orbit_target_yaw, smooth_alpha)
	_orbit_pitch = lerpf(_orbit_pitch, _orbit_target_pitch, smooth_alpha)
	_orbit_distance = lerpf(_orbit_distance, _orbit_target_distance, smooth_alpha)

	var orbit_xform: Transform3D = _compute_orbit_transform()
	var shake_pos: Vector3 = orbit_xform.basis * _sample_shake_vector(total_shake, 0.11, 32.0)
	_camera.transform = Transform3D(orbit_xform.basis, orbit_xform.origin + shake_pos)

	var target_fov: float = (BASE_FOV + 4.0) if is_boosting else BASE_FOV
	_current_fov = lerpf(_current_fov, target_fov, 1.0 - exp(-6.0 * delta))
	_camera.fov = _current_fov


func _compute_orbit_transform() -> Transform3D:
	var ship_xform: Transform3D = _ship.global_transform
	var ship_basis: Basis = ship_xform.basis.orthonormalized()

	var cos_pitch: float = cos(_orbit_pitch)
	var local_dir := Vector3(
		sin(_orbit_yaw) * cos_pitch,
		sin(_orbit_pitch),
		cos(_orbit_yaw) * cos_pitch
	)
	var cam_pos: Vector3 = ship_xform.origin + ship_basis * (local_dir * _orbit_distance)
	var focus_pos: Vector3 = ship_xform.origin + ship_basis.y * 0.25
	var look_basis: Basis = _safe_looking_at(focus_pos - cam_pos, ship_basis.y, ship_basis)
	return Transform3D(look_basis, cam_pos)


func _safe_looking_at(direction: Vector3, up: Vector3, fallback_basis: Basis) -> Basis:
	if direction.length_squared() < 0.0001:
		return fallback_basis
	var dir_n: Vector3 = direction.normalized()
	var up_n: Vector3 = up.normalized() if up.length_squared() > 0.0001 else Vector3.UP
	if absf(dir_n.dot(up_n)) > 0.995:
		up_n = fallback_basis.x if absf(dir_n.dot(fallback_basis.x)) < 0.95 else fallback_basis.z
	return Basis.looking_at(dir_n, up_n)


func _sample_shake_vector(intensity: float, amplitude: float, freq: float) -> Vector3:
	if intensity <= 0.0001:
		return Vector3.ZERO
	var scale: float = intensity * amplitude
	var t: float = _shake_time * freq
	return Vector3(
		sin(t * 1.0) * 0.65 + cos(t * 2.37) * 0.35,
		cos(t * 1.31) * 0.65 + sin(t * 2.71) * 0.35,
		sin(t * 1.73) * 0.5 + cos(t * 2.13) * 0.5
	) * scale
