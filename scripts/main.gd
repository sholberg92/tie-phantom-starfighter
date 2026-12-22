extends Node3D

var _space_env: SpaceEnvironment
var _target_arena: TargetArena
var _laser_system: LaserSystem
var _ship_root: Node3D
var _tie_ship: TiePhantomShip
var _cockpit: CockpitInterior
var _flight: FlightController
var _camera_rig: CameraRig
var _sound: SoundEngine
var _hud: HudOverlay

var _started: bool = false
var _show_help: bool = true
var _camera_mode: int = GameConfig.CameraMode.COCKPIT
var _fire_mode: int = GameConfig.FireMode.ALTERNATING

# Cloak state
var _cloak_active: bool = false
var _cloak_amount: float = 0.0
var _cloak_energy: float = 100.0
var _cloak_cooldown: float = 0.0
var _ambush_window: float = 0.0

# Weapons & ship status
var _weapon_energy: float = 100.0
var _fire_flash: float = 0.0
var _fired_cannons: Array[int] = []
var _hull: float = 100.0
var _shields: float = 100.0

# Scoring & targeting
var _score: int = 0
var _kills: int = 0
var _ambush_kills: int = 0
var _last_wave: int = 1
var _locked_target_id: String = ""
var _hit_flash: float = 0.0


func _ready() -> void:
	_build_world()


func _build_world() -> void:
	# 1. Space Environment & Imported Imperial Star Destroyer
	_space_env = SpaceEnvironment.new()
	_space_env.name = "SpaceEnvironment"
	add_child(_space_env)

	# 2. Target Dummies Arena
	_target_arena = TargetArena.new()
	_target_arena.name = "TargetArena"
	add_child(_target_arena)
	_target_arena.setup(Vector3.ZERO)

	# 3. Star Wars Elongated Teardrop Green Laser System
	_laser_system = LaserSystem.new()
	_laser_system.name = "LaserSystem"
	add_child(_laser_system)

	# 4. Player Ship Root (TIE/ph Phantom + Cockpit Interior)
	_ship_root = Node3D.new()
	_ship_root.name = "PlayerShipRoot"
	_ship_root.position = Vector3(0.0, 0.0, 0.0)
	add_child(_ship_root)

	_tie_ship = TiePhantomShip.new()
	_tie_ship.name = "TiePhantomShip"
	_ship_root.add_child(_tie_ship)

	_cockpit = CockpitInterior.new()
	_cockpit.name = "CockpitInterior"
	_ship_root.add_child(_cockpit)

	# 5. Flight Controller & Camera Rig
	_flight = FlightController.new()
	_flight.name = "FlightController"
	add_child(_flight)
	_flight.setup(_ship_root)
	_flight.set_active(false)

	_camera_rig = CameraRig.new()
	_camera_rig.name = "CameraRig"
	add_child(_camera_rig)
	_camera_rig.setup(_ship_root)
	_apply_camera_mode(GameConfig.CameraMode.COCKPIT)

	# 6. Procedural Star Wars Audio Engine
	_sound = SoundEngine.new()
	_sound.name = "SoundEngine"
	add_child(_sound)

	# 7. Imperial Tactical HUD Overlay
	_hud = HudOverlay.new()
	_hud.name = "HudOverlay"
	add_child(_hud)
	_hud.launch_requested.connect(_on_launch_requested)


func _on_launch_requested() -> void:
	if _started:
		return
	_started = true
	_show_help = true
	_flight.set_active(true)
	_hud.show_banner("TIE/ph PHANTOM LAUNCHED", "STYGIUM CLOAKING SYSTEM ONLINE — CLEAR ALL TARGETS", Color(0.25, 0.95, 1.0))


func _input(event: InputEvent) -> void:
	if not _started:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE:
				_on_launch_requested()
				get_viewport().set_input_as_handled()
				return
		return

	var vp_size := get_viewport().get_visible_rect().size
	_flight.handle_input_event(event, vp_size)
	_camera_rig.handle_orbit_input(event)


func _apply_camera_mode(mode: int) -> void:
	_camera_mode = mode % 3
	_camera_rig.set_mode(_camera_mode)
	_tie_ship.set_camera_mode(_camera_mode)
	_cockpit.set_camera_mode(_camera_mode)


func _set_cloak(active: bool, silent: bool = false) -> void:
	if active == _cloak_active:
		return
	if active:
		if _cloak_energy < 15.0 or _cloak_cooldown > 0.0:
			return
		_cloak_active = true
		if not silent:
			_sound.play_cloak_engage()
			_hud.show_banner("STYGIUM CLOAK ENGAGED", "OPTICAL & SENSOR SIGNATURE MASKED", Color(0.2, 0.92, 1.0))
	else:
		var was_cloaked := _cloak_amount > 0.35
		_cloak_active = false
		_cloak_cooldown = 0.65
		if was_cloaked:
			_ambush_window = 3.8
		if not silent:
			_sound.play_cloak_disengage()
			if was_cloaked:
				_hud.show_banner("DECLOAKED — AMBUSH WINDOW", "3.8s STEALTH STRIKE BONUS ACTIVE", Color(0.35, 1.0, 0.55))


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	var vp_size := get_viewport().get_visible_rect().size

	# 1. Update Flight Controls
	var flight_state: Dictionary = _flight.update_flight(dt, vp_size)

	# Process one-shot toggles
	if flight_state.get("camera_toggle_3p", false):
		var next_mode: int = GameConfig.CameraMode.CHASE if _camera_mode != GameConfig.CameraMode.CHASE else GameConfig.CameraMode.COCKPIT
		_apply_camera_mode(next_mode)
		_sound.play_fire_mode_switch()
		_hud.show_banner("VIEW: " + GameConfig.CAMERA_MODE_NAMES[_camera_mode], "PRESS [C] TO TOGGLE 1ST / 3RD PERSON  •  [V] FOR ORBIT", Color(0.85, 0.92, 1.0))
	elif flight_state.get("camera_cycled", false):
		_apply_camera_mode(_camera_mode + 1)
		_sound.play_fire_mode_switch()
		_hud.show_banner("CAMERA: " + GameConfig.CAMERA_MODE_NAMES[_camera_mode], "", Color(0.85, 0.92, 1.0))

	var new_fire_mode: int = flight_state.get("fire_mode_changed", -1)
	if new_fire_mode >= 0:
		_fire_mode = new_fire_mode % 3
		_sound.play_fire_mode_switch()
		_hud.show_banner("WEAPONS: " + GameConfig.FIRE_MODE_NAMES[_fire_mode], "", Color(0.3, 1.0, 0.45))

	if flight_state.get("cloak_toggled", false):
		_set_cloak(not _cloak_active)

	if flight_state.get("reset_targets", false):
		_target_arena.reset_arena()
		_last_wave = _target_arena.get_wave()
		_hud.show_banner("TARGET RANGE RESET", "FRESH TARGET WAVE DEPLOYED", Color(1.0, 0.72, 0.25))

	if flight_state.get("toggle_help", false):
		_show_help = not _show_help

	if flight_state.get("toggle_mute", false):
		_sound.set_muted(not _sound.is_muted())

	# 2. Update Stygium Cloaking Device Transition & Energy
	_cloak_cooldown = maxf(0.0, _cloak_cooldown - dt)
	_ambush_window = maxf(0.0, _ambush_window - dt)

	if _cloak_active:
		_cloak_amount = minf(1.0, _cloak_amount + dt / 1.05)
		_cloak_energy = maxf(0.0, _cloak_energy - 9.5 * dt)
		if _cloak_energy <= 0.1:
			_set_cloak(false)
			_hud.show_banner("STYGIUM CORE DEPLETED", "RECHARGING CLOAKING FIELD", Color(1.0, 0.45, 0.2))
	else:
		_cloak_amount = maxf(0.0, _cloak_amount - dt / 0.75)
		_cloak_energy = minf(100.0, _cloak_energy + 13.5 * dt)

	# 3. Update Targets & Compute Camera + Target Snapshots
	var player_cloaked := _cloak_amount > 0.55
	_target_arena.update_targets(dt, _ship_root.global_position, player_cloaked)

	var current_wave := _target_arena.get_wave()
	if current_wave != _last_wave:
		_last_wave = current_wave
		_hud.show_banner("WAVE %d DEPLOYED" % current_wave, "NEW REBEL TARGET SQUADRON INBOUND", Color(1.0, 0.65, 0.2))

	_fire_flash = maxf(0.0, _fire_flash - dt * 7.5)
	_hit_flash = maxf(0.0, _hit_flash - dt * 5.0)
	_weapon_energy = minf(100.0, _weapon_energy + 22.0 * dt)

	_camera_rig.update_camera(dt, flight_state, _fire_flash, _cloak_amount)
	var cam := _camera_rig.get_camera()

	var targets_snap: Array[Dictionary] = _target_arena.get_targets_snapshot(
		cam,
		_ship_root.global_transform,
		_laser_system.get_bolt_speed()
	)

	# Find best locked target closest to the FIXED CENTER BORESIGHT (Star Wars: Squadrons style)
	var aim_ndc: Vector2 = flight_state.get("aim_ndc", Vector2.ZERO)
	var boresight_screen := vp_size * 0.5
	var locked_target: Dictionary = {}
	var best_score: float = INF
	for t in targets_snap:
		if not t.get("in_front", false):
			continue
		var sp: Vector2 = t.get("screen_pos", Vector2.ZERO)
		var px_dist := sp.distance_to(boresight_screen)
		if px_dist < 280.0 and px_dist < best_score:
			best_score = px_dist
			locked_target = t

	var new_lock_id: String = locked_target.get("id", "")
	if new_lock_id != "" and new_lock_id != _locked_target_id and _started:
		_sound.play_lock_acquired()
	_locked_target_id = new_lock_id

	# 4. Handle Laser Firing with Smart Convergence
	_fired_cannons.clear()
	if _started and flight_state.get("firing", false):
		# Firing automatically breaks cloak and grants Stygium Ambush Bonus!
		if _cloak_active:
			_set_cloak(false)

		# Determine exact 3D convergence aim point straight down fixed ship boresight
		var aim_point := _compute_aim_point(cam, boresight_screen, locked_target)
		var muzzles: Array[Transform3D] = []
		for i in range(GameConfig.CANNON_MUZZLES.size()):
			muzzles.append(_tie_ship.get_muzzle_global_transform(i))

		var fire_res: Dictionary = _laser_system.fire(
			muzzles,
			flight_state.get("velocity", Vector3.ZERO),
			aim_point,
			_fire_mode,
			_weapon_energy
		)
		if fire_res.get("fired", false):
			var indices: Array = fire_res.get("cannon_indices", [])
			for idx in indices:
				_fired_cannons.append(int(idx))
			_weapon_energy = maxf(0.0, _weapon_energy - float(fire_res.get("energy_cost", 4.0)))
			_fire_flash = 1.0
			_camera_rig.add_shake(0.14 if _fire_mode == GameConfig.FireMode.SALVO else 0.06)
			if _fired_cannons.size() > 0:
				_sound.play_laser(_fired_cannons[0], _fire_mode == GameConfig.FireMode.SALVO)

	# 5. Update Laser Bolts & Process Hits / Explosions
	var is_ambush := _ambush_window > 0.0
	var hits: Array[Dictionary] = _laser_system.update_bolts(dt, _target_arena, is_ambush)
	for hit in hits:
		var destroyed: bool = hit.get("destroyed", false)
		var shield_hit: bool = hit.get("shield_hit", false)
		var ambush_bonus: bool = hit.get("ambush_bonus", false)
		var pts: int = int(hit.get("points", 0))
		_hit_flash = 1.0
		_hud.trigger_hit_marker(destroyed, shield_hit)
		if destroyed:
			_kills += 1
			_score += pts
			_sound.play_explosion(pts >= 300)
			_camera_rig.add_shake(0.28)
			if ambush_bonus:
				_ambush_kills += 1
				_hud.show_banner(
					"STYGIUM AMBUSH KILL  +%d" % pts,
					"%s ELIMINATED FROM STEALTH" % str(hit.get("target_name", "TARGET")),
					Color(0.25, 1.0, 0.85)
				)
			else:
				_hud.show_banner(
					"%s DESTROYED  +%d" % [str(hit.get("target_name", "TARGET")), pts],
					"",
					Color(0.35, 1.0, 0.45)
				)
		else:
			_sound.play_hit(shield_hit)

	# 6. Update Ship Visuals, Space Environment, Cockpit Interior, Audio, and HUD
	var throttle: float = float(flight_state.get("throttle", 0.0))
	var speed: float = float(flight_state.get("speed", 0.0))
	var is_boosting: bool = bool(flight_state.get("is_boosting", false))

	_tie_ship.update_visuals(dt, _cloak_amount, throttle, is_boosting, _fire_flash)
	_space_env.update_environment(
		dt,
		_ship_root.global_position,
		flight_state.get("velocity", Vector3.ZERO),
		is_boosting
	)

	var sd_world_pos := _space_env.get_star_destroyer_position()
	var sd_rel := _ship_root.global_transform.affine_inverse() * sd_world_pos

	var radar_targets: Array[Dictionary] = []
	for t in targets_snap:
		radar_targets.append({
			"rel_pos": t.get("rel_pos", Vector3.ZERO),
			"locked": t.get("id", "") == _locked_target_id,
			"kind": t.get("kind", 0),
			"alerted": t.get("alerted", true),
		})

	_cockpit.update_cockpit(dt, {
		"pitch_input": flight_state.get("pitch_input", 0.0),
		"yaw_input": flight_state.get("yaw_input", 0.0),
		"roll_input": flight_state.get("roll_input", 0.0),
		"aim_ndc": aim_ndc,
		"throttle": throttle,
		"speed": speed,
		"is_boosting": is_boosting,
		"boost_energy": flight_state.get("boost_energy", 100.0),
		"cloak_active": _cloak_active,
		"cloak_amount": _cloak_amount,
		"cloak_energy": _cloak_energy,
		"weapon_energy": _weapon_energy,
		"fire_mode": _fire_mode,
		"fire_flash": _fire_flash,
		"fired_cannons": _fired_cannons,
		"hull": _hull,
		"shields": _shields,
		"score": _score,
		"wave": current_wave,
		"targets_radar": radar_targets,
		"star_destroyer_rel": sd_rel,
		"has_lock": not locked_target.is_empty(),
		"lock_distance": float(locked_target.get("distance", 0.0)),
		"hit_flash": _hit_flash,
	})

	_sound.update_engine(
		dt,
		throttle,
		clampf(speed / 105.0, 0.0, 2.0),
		is_boosting,
		_cloak_amount,
		_started
	)

	_hud.update_hud({
		"started": _started,
		"show_help": _show_help,
		"muted": _sound.is_muted(),
		"camera_mode": _camera_mode,
		"fire_mode": _fire_mode,
		"speed": speed,
		"throttle": throttle,
		"is_boosting": is_boosting,
		"boost_energy": flight_state.get("boost_energy", 100.0),
		"weapon_energy": _weapon_energy,
		"cloak_active": _cloak_active,
		"cloak_amount": _cloak_amount,
		"cloak_energy": _cloak_energy,
		"ambush_window": _ambush_window,
		"aim_ndc": aim_ndc,
		"mouse_captured": flight_state.get("mouse_captured", true),
		"score": _score,
		"kills": _kills,
		"ambush_kills": _ambush_kills,
		"wave": current_wave,
		"active_targets": _target_arena.get_active_count(),
		"total_wave_targets": _target_arena.get_total_wave_count(),
		"targets": targets_snap,
		"locked_target": locked_target,
	})


func _compute_aim_point(cam: Camera3D, boresight_screen: Vector2, locked_target: Dictionary) -> Vector3:
	# Star Wars: Squadrons fixed boresight firing: lasers always fire straight ahead down the
	# ship's nose boresight, converging at locked target distance (or 320m), with subtle
	# standard-laser gimbal convergence ONLY when the target's lead pip is inside a tight 44px cone!
	var ship_fwd := (-_ship_root.global_transform.basis.z).normalized()
	var ship_origin := _ship_root.global_position
	var converge_dist := 320.0
	if not locked_target.is_empty():
		var dist: float = float(locked_target.get("distance", 320.0))
		converge_dist = clampf(dist, 45.0, 900.0)
		if locked_target.get("lead_in_front", false):
			var lead_sp: Vector2 = locked_target.get("lead_screen_pos", Vector2.ZERO)
			if lead_sp.distance_to(boresight_screen) < 44.0:
				var world_pos: Vector3 = locked_target.get("world_pos", Vector3.ZERO)
				var vel: Vector3 = locked_target.get("velocity", Vector3.ZERO)
				var t_flight := dist / _laser_system.get_bolt_speed()
				return world_pos + vel * t_flight
	return ship_origin + ship_fwd * converge_dist
