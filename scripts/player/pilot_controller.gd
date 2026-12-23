class_name PilotController
extends CharacterBody3D

## First-person walkable Imperial TIE Pilot controller for exploring the Orbital Hangar Bay.
## Supports smooth WASD walking, Shift sprint, Space jump, sinusoidal headbob with footstep
## signals, E-key interaction to board the TIE Phantom, and elevator ride camera handoff.

signal footstep_triggered()

const CAPSULE_RADIUS: float = 0.34
const CAPSULE_HEIGHT: float = 1.72
const HALF_HEIGHT: float = CAPSULE_HEIGHT * 0.5
const HEAD_BASE_Y: float = 0.68

const CAMERA_FOV: float = 74.0
const CAMERA_NEAR: float = 0.05
const CAMERA_FAR: float = 9000.0
const MOUSE_SENSITIVITY: float = 0.0024
const PITCH_LIMIT_RAD: float = 82.0 * PI / 180.0

const WALK_SPEED: float = 4.8
const SPRINT_SPEED: float = 7.8
const JUMP_VELOCITY: float = 5.4
const GRAVITY: float = 15.0
const GROUND_ACCEL: float = 14.0
const AIR_ACCEL: float = 4.5

const BOB_AMPLITUDE: float = 0.042
const BOB_FREQ_WALK: float = 9.2
const BOB_FREQ_SPRINT: float = 13.4

var _collision: CollisionShape3D = null
var _head: Node3D = null
var _camera: Camera3D = null

var _active: bool = false
var _riding_elevator: bool = false
var _mouse_captured: bool = false
var _pitch: float = 0.0
var _bob_phase: float = 0.0
var _pending_interact: bool = false


func _init() -> void:
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = 0.25
	_ensure_rig()


func _ready() -> void:
	_ensure_rig()


func _ensure_rig() -> void:
	if not is_instance_valid(_collision):
		_collision = CollisionShape3D.new()
		_collision.name = "PilotCollider"
		var capsule := CapsuleShape3D.new()
		capsule.radius = CAPSULE_RADIUS
		capsule.height = CAPSULE_HEIGHT
		_collision.shape = capsule
		_collision.position = Vector3.ZERO
		add_child(_collision)

	if not is_instance_valid(_head):
		_head = Node3D.new()
		_head.name = "Head"
		_head.position = Vector3(0.0, HEAD_BASE_Y, 0.0)
		add_child(_head)

	if not is_instance_valid(_camera):
		_camera = Camera3D.new()
		_camera.name = "PilotCamera"
		_camera.fov = CAMERA_FOV
		_camera.near = CAMERA_NEAR
		_camera.far = CAMERA_FAR
		_camera.current = false
		_head.add_child(_camera)


func set_pilot_active(enabled: bool) -> void:
	_ensure_rig()
	_active = enabled
	if _active:
		_riding_elevator = false
		_collision.disabled = false
		_camera.current = true
		_pending_interact = false
		_capture_mouse(true)
	else:
		_riding_elevator = false
		_mouse_captured = false
		_pending_interact = false
		velocity = Vector3.ZERO
		_camera.current = false


func set_elevator_ride(platform_world_pos: Vector3, look_basis: Basis) -> void:
	_ensure_rig()
	_active = false
	_riding_elevator = true
	_collision.disabled = true
	_pending_interact = false
	velocity = Vector3.ZERO

	# Place pilot feet smoothly on the elevator platform surface
	global_position = platform_world_pos + Vector3(0.0, HALF_HEIGHT, 0.0)

	var clean_basis: Basis = look_basis.orthonormalized()
	var fwd: Vector3 = -clean_basis.z
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	if flat_fwd.length_squared() > 0.0001:
		var target_yaw: float = atan2(-flat_fwd.x, -flat_fwd.z)
		rotation = Vector3(0.0, target_yaw, 0.0)

	_pitch = clampf(asin(clampf(fwd.y, -1.0, 1.0)), -PITCH_LIMIT_RAD, PITCH_LIMIT_RAD)
	_head.position = Vector3(0.0, HEAD_BASE_Y, 0.0)
	_head.rotation = Vector3(_pitch, 0.0, 0.0)
	_camera.current = true


func enter_on_foot_at(world_pos: Vector3, yaw_angle: float) -> void:
	_ensure_rig()
	_riding_elevator = false
	_collision.disabled = false
	velocity = Vector3.ZERO
	global_position = world_pos + Vector3(0.0, HALF_HEIGHT + 0.02, 0.0)
	rotation = Vector3(0.0, yaw_angle, 0.0)
	_pitch = 0.0
	_bob_phase = 0.0
	_head.position = Vector3(0.0, HEAD_BASE_Y, 0.0)
	_head.rotation = Vector3.ZERO
	set_pilot_active(true)


func consume_interact() -> bool:
	var pressed: bool = _pending_interact
	_pending_interact = false
	return pressed


func get_camera() -> Camera3D:
	_ensure_rig()
	return _camera


func is_mouse_captured() -> bool:
	return _mouse_captured


func _capture_mouse(capture: bool) -> void:
	_mouse_captured = capture
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if not _active or _riding_elevator or event == null:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not _mouse_captured:
			_capture_mouse(true)
			return
		return

	if event is InputEventMouseMotion:
		if not _mouse_captured:
			return
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		rotate_y(-motion.relative.x * MOUSE_SENSITIVITY)
		_pitch = clampf(_pitch - motion.relative.y * MOUSE_SENSITIVITY, -PITCH_LIMIT_RAD, PITCH_LIMIT_RAD)
		_head.rotation.x = _pitch
		return

	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if not key_ev.pressed or key_ev.echo:
			return
		if key_ev.keycode == KEY_ESCAPE:
			_capture_mouse(not _mouse_captured)
		elif key_ev.keycode == KEY_E:
			_pending_interact = true


func _physics_process(delta: float) -> void:
	if not _active or _riding_elevator or delta <= 0.0:
		return

	var input_z: float = (1.0 if Input.is_key_pressed(KEY_S) else 0.0) - (1.0 if Input.is_key_pressed(KEY_W) else 0.0)
	var input_x: float = (1.0 if Input.is_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) else 0.0)

	var wish_local := Vector3(input_x, 0.0, input_z)
	if wish_local.length_squared() > 0.001:
		wish_local = wish_local.normalized()

	var wish_world: Vector3 = global_transform.basis * wish_local
	wish_world.y = 0.0
	if wish_world.length_squared() > 0.001:
		wish_world = wish_world.normalized()

	var is_sprinting: bool = Input.is_key_pressed(KEY_SHIFT)
	var target_speed: float = SPRINT_SPEED if is_sprinting else WALK_SPEED

	var on_floor: bool = is_on_floor()
	var accel: float = GROUND_ACCEL if on_floor else AIR_ACCEL
	var horiz_alpha: float = 1.0 - exp(-accel * delta)

	velocity.x = lerpf(velocity.x, wish_world.x * target_speed, horiz_alpha)
	velocity.z = lerpf(velocity.z, wish_world.z * target_speed, horiz_alpha)

	if not on_floor:
		velocity.y -= GRAVITY * delta
	elif Input.is_key_pressed(KEY_SPACE):
		velocity.y = JUMP_VELOCITY

	move_and_slide()

	# Sinusoidal walking headbob + stride-trough footstep trigger
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 0.45:
		var sprint_blend: float = clampf((horiz_speed - WALK_SPEED) / maxf(SPRINT_SPEED - WALK_SPEED, 0.01), 0.0, 1.0)
		var step_freq: float = lerpf(BOB_FREQ_WALK, BOB_FREQ_SPRINT, sprint_blend)
		var prev_phase: float = _bob_phase
		_bob_phase += delta * step_freq

		# Detect exact trough of sin(_bob_phase) at (1.5*PI + k*TAU)
		var prev_trough: int = int(floor((prev_phase + PI * 0.5) / TAU))
		var cur_trough: int = int(floor((_bob_phase + PI * 0.5) / TAU))
		if cur_trough > prev_trough:
			footstep_triggered.emit()

		var amp_scale: float = clampf(horiz_speed / WALK_SPEED, 0.35, 1.18)
		var bob_y: float = sin(_bob_phase) * BOB_AMPLITUDE * amp_scale
		var bob_x: float = cos(_bob_phase * 0.5) * (BOB_AMPLITUDE * 0.42) * amp_scale
		var bob_alpha: float = 1.0 - exp(-14.0 * delta)
		_head.position = _head.position.lerp(Vector3(bob_x, HEAD_BASE_Y + bob_y, 0.0), bob_alpha)
	else:
		var settle_alpha: float = 1.0 - exp(-10.0 * delta)
		_head.position = _head.position.lerp(Vector3(0.0, HEAD_BASE_Y, 0.0), settle_alpha)
