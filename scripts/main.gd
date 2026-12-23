extends Node3D

var _space_env: SpaceEnvironment
var _station: SpaceStation
var _target_arena: TargetArena
var _laser_system: LaserSystem
var _ship_root: Node3D
var _tie_ship: TiePhantomShip
var _cockpit: CockpitInterior
var _flight: FlightController
var _camera_rig: CameraRig
var _pilot: PilotController
var _sound: SoundEngine
var _hud: HudOverlay

var _started: bool = false
var _show_help: bool = false
var _camera_mode: int = GameConfig.CameraMode.COCKPIT
var _fire_mode: int = GameConfig.FireMode.ALTERNATING
var _player_mode: int = GameConfig.PlayerMode.FLIGHT

# Boarding / Elevator Hatch transition state
var _boarding_timer: float = 0.0
const BOARDING_EXIT_DURATION: float = 1.85
const BOARDING_ENTER_DURATION: float = 1.65
var _hatch_amount: float = 0.0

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
	# 1. Space Environment, High-Fidelity Asteroids, Gas Giant, Nebula & Imported Star Destroyer
	_space_env = SpaceEnvironment.new()
	_space_env.name = "SpaceEnvironment"
	add_child(_space_env)

	# 2. Imperial Orbital Space Station with Pass-Through Magcon Hangar Shield & Walkable Bay
	_station = SpaceStation.new()
	_station.name = "SpaceStation"
	add_child(_station)

	# 3. Target Dummies Arena
	_target_arena = TargetArena.new()
	_target_arena.name = "TargetArena"
	add_child(_target_arena)
	_target_arena.setup(Vector3.ZERO)

	# 4. Star Wars Elongated Teardrop Green Laser System
	_laser_system = LaserSystem.new()
	_laser_system.name = "LaserSystem"
	add_child(_laser_system)

	# 5. Player Ship Root (TIE/ph Phantom + Immersive Cockpit Interior)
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

	# 6. Flight Controller & Camera Rig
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

	# 7. Walkable 1st-Person Imperial Pilot Controller
	_pilot = PilotController.new()
	_pilot.name = "PilotController"
	_pilot.visible = false
	add_child(_pilot)
	_pilot.set_pilot_active(false)

	# 8. Procedural Star Wars Audio Engine
	_sound = SoundEngine.new()
	_sound.name = "SoundEngine"
	add_child(_sound)
	_pilot.footstep_triggered.connect(_sound.play_footstep)

	# 9. Immersive Diegetic Cockpit HUD & On-Foot Overlay
	_hud = HudOverlay.new()
	_hud.name = "HudOverlay"
	add_child(_hud)
	_hud.launch_requested.connect(_on_launch_requested)


func _on_launch_requested() -> void:
	if _started:
		return
	_started = true
	_show_help = false
	_player_mode = GameConfig.PlayerMode.FLIGHT
	_flight.set_active(true)
	_camera_rig.set_camera_active(true)
	_hud.show_banner(
		"TIE/ph PHANTOM LAUNCHED",
		"ORBITAL HANGAR BAY TO STARBOARD — PRESS [G] TO DEPLOY GEAR & LAND",
		Color(0.25, 0.95, 1.0)
	)


func _input(event: InputEvent) -> void:
	if not _started:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE:
				_on_launch_requested()
				get_viewport().set_input_as_handled()
				return
		return

	if _player_mode == GameConfig.PlayerMode.ON_FOOT:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_M:
				_sound.set_muted(not _sound.is_muted())
			elif event.keycode == KEY_H:
				_show_help = not _show_help
		return

	if _player_mode == GameConfig.PlayerMode.BOARDING_EXIT or _player_mode == GameConfig.PlayerMode.BOARDING_ENTER:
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
		if _cloak_energy < 15.0 or _cloak_cooldown > 0.0 or _player_mode != GameConfig.PlayerMode.FLIGHT:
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


func _begin_boarding_exit() -> void:
	if _player_mode != GameConfig.PlayerMode.LANDED:
		return
	_player_mode = GameConfig.PlayerMode.BOARDING_EXIT
	_boarding_timer = 0.0
	_set_cloak(false, true)
	_flight.set_active(false)
	_tie_ship.set_landed_collision_enabled(true)
	_tie_ship.set_camera_mode(GameConfig.CameraMode.CHASE)
	_cockpit.set_camera_mode(GameConfig.CameraMode.CHASE)
	_camera_rig.set_camera_active(false)
	_pilot.visible = true
	_pilot.set_pilot_active(false)
	var pilot_cam := _pilot.get_camera()
	if pilot_cam != null:
		pilot_cam.current = true
	_sound.play_elevator_hatch(true)
	_hud.show_banner("VENTRAL ELEVATOR HATCH DEPLOYING", "DESCENDING TO HANGAR DECK", Color(0.28, 0.92, 1.0))


func _finish_boarding_exit() -> void:
	_player_mode = GameConfig.PlayerMode.ON_FOOT
	_hatch_amount = 1.0
	_tie_ship.set_elevator_hatch(1.0)
	_tie_ship.set_landed_collision_enabled(true)
	var plat_pos := _tie_ship.get_elevator_platform_global_pos()
	var ship_fwd := (-_ship_root.global_transform.basis.z)
	ship_fwd.y = 0.0
	if ship_fwd.length_squared() < 0.001:
		ship_fwd = Vector3.FORWARD
	else:
		ship_fwd = ship_fwd.normalized()
	# Step pilot cleanly onto the lowered elevator platform looking outward along ship nose
	var yaw_angle := atan2(-ship_fwd.x, -ship_fwd.z)
	_pilot.enter_on_foot_at(plat_pos + Vector3(0.0, 0.14, 0.0) + ship_fwd * 0.45, yaw_angle)
	_hud.show_banner("ON FOOT — IMPERIAL HANGAR BAY", "EXPLORE THE BAY OR PRESS [E] AT THE HATCH TO RE-BOARD", Color(0.32, 0.96, 0.78))


func _begin_boarding_enter() -> void:
	if _player_mode != GameConfig.PlayerMode.ON_FOOT:
		return
	_player_mode = GameConfig.PlayerMode.BOARDING_ENTER
	_boarding_timer = 0.0
	_pilot.set_pilot_active(false)
	var pilot_cam := _pilot.get_camera()
	if pilot_cam != null:
		pilot_cam.current = true
	_sound.play_elevator_hatch(false)
	_hud.show_banner("BOARDING TIE/ph PHANTOM", "ASCENDING VENTRAL ELEVATOR HATCH", Color(0.28, 0.92, 1.0))


func _finish_boarding_enter() -> void:
	_player_mode = GameConfig.PlayerMode.LANDED
	_hatch_amount = 0.0
	_tie_ship.set_elevator_hatch(0.0)
	_pilot.set_pilot_active(false)
	_pilot.visible = false
	_camera_rig.set_camera_active(true)
	_apply_camera_mode(GameConfig.CameraMode.COCKPIT)
	_flight.set_landed_state(true, true)
	_flight.set_active(true)
	_hud.show_banner("COCKPIT SEALED — SYSTEMS STANDBY", "PRESS [G] OR HOLD [SPACE] TO POWER UP & TAKE OFF", Color(0.35, 1.0, 0.55))


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	var vp_size := get_viewport().get_visible_rect().size

	# 1. Update Orbital Space Station & Magcon Shield
	var active_player_pos: Vector3 = _pilot.global_position if _player_mode == GameConfig.PlayerMode.ON_FOOT else _ship_root.global_position
	var station_info: Dictionary = _station.update_station(
		dt,
		_ship_root.global_position,
		active_player_pos,
		_flight.is_gear_deployed()
	)
	_flight.set_station_context(station_info)

	if bool(station_info.get("shield_crossed_now", false)) and _player_mode == GameConfig.PlayerMode.FLIGHT:
		_sound.play_shield_pass()
		_camera_rig.add_shake(0.16)
		if bool(station_info.get("in_hangar", false)):
			_hud.show_banner("MAGCON SHIELD CLEARED — HANGAR BAY", "DEPLOY GEAR [G] & ALIGN OVER PAD 01", Color(0.25, 0.95, 1.0))
		else:
			_hud.show_banner("DEPARTED HANGAR BAY", "PRESS [G] TO RETRACT LANDING GEAR", Color(0.45, 0.92, 1.0))

	# 2. Handle Elevator Boarding Transitions & On-Foot Mode
	var can_board_ship := false
	if _player_mode == GameConfig.PlayerMode.BOARDING_EXIT:
		_boarding_timer += dt
		var u := clampf(_boarding_timer / BOARDING_EXIT_DURATION, 0.0, 1.0)
		_hatch_amount = u
		_tie_ship.set_elevator_hatch(_hatch_amount)
		var plat_pos := _tie_ship.get_elevator_platform_global_pos()
		_pilot.set_elevator_ride(plat_pos + Vector3(0.0, 0.08, 0.0), _ship_root.global_transform.basis)
		if u >= 1.0:
			_finish_boarding_exit()
	elif _player_mode == GameConfig.PlayerMode.BOARDING_ENTER:
		_boarding_timer += dt
		var u := clampf(_boarding_timer / BOARDING_ENTER_DURATION, 0.0, 1.0)
		_hatch_amount = 1.0 - u
		_tie_ship.set_elevator_hatch(_hatch_amount)
		var plat_pos := _tie_ship.get_elevator_platform_global_pos()
		_pilot.set_elevator_ride(plat_pos + Vector3(0.0, 0.08, 0.0), _ship_root.global_transform.basis)
		if u >= 1.0:
			_finish_boarding_enter()
	elif _player_mode == GameConfig.PlayerMode.ON_FOOT:
		var plat_pos := _tie_ship.get_elevator_platform_global_pos()
		var horiz_dist := Vector2(_pilot.global_position.x - plat_pos.x, _pilot.global_position.z - plat_pos.z).length()
		var vert_dist := absf(_pilot.global_position.y - plat_pos.y)
		can_board_ship = horiz_dist <= 4.2 and vert_dist <= 3.0
		if can_board_ship and _pilot.consume_interact():
			_begin_boarding_enter()

	# 3. Update Flight / Landed State
	var flight_state: Dictionary = _flight.update_flight(dt, vp_size)

	if _player_mode == GameConfig.PlayerMode.FLIGHT or _player_mode == GameConfig.PlayerMode.LANDED:
		if bool(flight_state.get("gear_toggled", false)):
			var deployed_now: bool = bool(flight_state.get("gear_deployed", false))
			_sound.play_landing_gear(deployed_now)
			if deployed_now:
				_hud.show_banner("LANDING GEAR DEPLOYED", "REPULSORLIFT MODE — [SPACE] UP  •  [SHIFT] DESCEND", Color(0.32, 0.96, 0.65))
			else:
				_hud.show_banner("LANDING GEAR RETRACTED", "FULL COMBAT THRUST RESTORED", Color(0.85, 0.92, 1.0))

		if bool(flight_state.get("touchdown_now", false)):
			_player_mode = GameConfig.PlayerMode.LANDED
			_set_cloak(false, true)
			_tie_ship.set_landed_collision_enabled(true)
			_sound.play_touchdown_maglock()
			_camera_rig.add_shake(0.24)
			_hud.show_banner("TOUCHDOWN — MAG-LOCK ENGAGED", "PRESS [E] TO EXIT VIA ELEVATOR HATCH  •  [G] TO TAKE OFF", Color(0.32, 1.0, 0.58))

		if bool(flight_state.get("takeoff_now", false)):
			_player_mode = GameConfig.PlayerMode.FLIGHT
			_tie_ship.set_landed_collision_enabled(false)
			_sound.play_takeoff_spool()
			_camera_rig.add_shake(0.18)
			_hud.show_banner("MAG-LOCK RELEASED — LIFTOFF", "FLY OUT THROUGH THE MAGCON SHIELD & PRESS [G] TO RETRACT GEAR", Color(0.35, 0.95, 1.0))

		if _player_mode == GameConfig.PlayerMode.LANDED and bool(flight_state.get("exit_ship_requested", false)):
			_begin_boarding_exit()

		# Camera & weapon toggles
		if bool(flight_state.get("camera_toggle_3p", false)):
			var next_mode: int = GameConfig.CameraMode.CHASE if _camera_mode != GameConfig.CameraMode.CHASE else GameConfig.CameraMode.COCKPIT
			_apply_camera_mode(next_mode)
			_sound.play_fire_mode_switch()
			_hud.show_banner("VIEW: " + GameConfig.CAMERA_MODE_NAMES[_camera_mode], "PRESS [C] TO TOGGLE 1ST / 3RD PERSON  •  [V] FOR ORBIT", Color(0.85, 0.92, 1.0))
		elif bool(flight_state.get("camera_cycled", false)):
			_apply_camera_mode(_camera_mode + 1)
			_sound.play_fire_mode_switch()
			_hud.show_banner("CAMERA: " + GameConfig.CAMERA_MODE_NAMES[_camera_mode], "", Color(0.85, 0.92, 1.0))

		var new_fire_mode: int = int(flight_state.get("fire_mode_changed", -1))
		if new_fire_mode >= 0:
			_fire_mode = new_fire_mode % 3
			_sound.play_fire_mode_switch()
			_hud.show_banner("WEAPONS: " + GameConfig.FIRE_MODE_NAMES[_fire_mode], "", Color(0.3, 1.0, 0.45))

		if bool(flight_state.get("cloak_toggled", false)):
			_set_cloak(not _cloak_active)

		if bool(flight_state.get("reset_targets", false)):
			_target_arena.reset_arena()
			_last_wave = _target_arena.get_wave()
			_hud.show_banner("TARGET RANGE RESET", "FRESH TARGET WAVE DEPLOYED", Color(1.0, 0.72, 0.25))

		if bool(flight_state.get("toggle_help", false)):
			_show_help = not _show_help

		if bool(flight_state.get("toggle_mute", false)):
			_sound.set_muted(not _sound.is_muted())

	# 4. Animate Landing Gear & Stygium Cloaking Device
	_tie_ship.set_landing_gear(_flight.is_gear_deployed(), dt)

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

	# 5. Update Targets & Camera
	var player_cloaked := _cloak_amount > 0.55
	_target_arena.update_targets(dt, _ship_root.global_position, player_cloaked)

	var current_wave := _target_arena.get_wave()
	if current_wave != _last_wave:
		_last_wave = current_wave
		_hud.show_banner("WAVE %d DEPLOYED" % current_wave, "NEW REBEL TARGET SQUADRON INBOUND", Color(1.0, 0.65, 0.2))

	_fire_flash = maxf(0.0, _fire_flash - dt * 7.5)
	_hit_flash = maxf(0.0, _hit_flash - dt * 5.0)
	_weapon_energy = minf(100.0, _weapon_energy + 22.0 * dt)

	if _player_mode == GameConfig.PlayerMode.FLIGHT or _player_mode == GameConfig.PlayerMode.LANDED:
		_camera_rig.update_camera(dt, flight_state, _fire_flash, _cloak_amount)

	var active_cam: Camera3D = _pilot.get_camera() if (_player_mode >= GameConfig.PlayerMode.BOARDING_EXIT) else _camera_rig.get_camera()
	var targets_snap: Array[Dictionary] = _target_arena.get_targets_snapshot(
		active_cam,
		_ship_root.global_transform,
		_laser_system.get_bolt_speed()
	)

	# Find locked target closest to fixed center boresight
	var aim_ndc: Vector2 = flight_state.get("aim_ndc", Vector2.ZERO)
	var boresight_screen := vp_size * 0.5
	var locked_target: Dictionary = {}
	var best_score: float = INF
	if _player_mode == GameConfig.PlayerMode.FLIGHT:
		for t in targets_snap:
			if not t.get("in_front", false):
				continue
			var sp: Vector2 = t.get("screen_pos", Vector2.ZERO)
			var px_dist := sp.distance_to(boresight_screen)
			if px_dist < 280.0 and px_dist < best_score:
				best_score = px_dist
				locked_target = t

	var new_lock_id: String = locked_target.get("id", "")
	if new_lock_id != "" and new_lock_id != _locked_target_id and _started and _player_mode == GameConfig.PlayerMode.FLIGHT:
		_sound.play_lock_acquired()
	_locked_target_id = new_lock_id

	# 6. Handle Laser Firing (only in active combat flight with landing gear retracted)
	_fired_cannons.clear()
	if _started and _player_mode == GameConfig.PlayerMode.FLIGHT and not _flight.is_gear_deployed() and bool(flight_state.get("firing", false)):
		if _cloak_active:
			_set_cloak(false)

		var aim_point := _compute_aim_point(active_cam, boresight_screen, locked_target)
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
		if bool(fire_res.get("fired", false)):
			var indices: Array = fire_res.get("cannon_indices", [])
			for idx in indices:
				_fired_cannons.append(int(idx))
			_weapon_energy = maxf(0.0, _weapon_energy - float(fire_res.get("energy_cost", 4.0)))
			_fire_flash = 1.0
			_camera_rig.add_shake(0.14 if _fire_mode == GameConfig.FireMode.SALVO else 0.06)
			if _fired_cannons.size() > 0:
				_sound.play_laser(_fired_cannons[0], _fire_mode == GameConfig.FireMode.SALVO)

	# 7. Update Laser Bolts & Process Hits / Explosions
	var is_ambush := _ambush_window > 0.0
	var hits: Array[Dictionary] = _laser_system.update_bolts(dt, _target_arena, is_ambush)
	for hit in hits:
		var destroyed: bool = bool(hit.get("destroyed", false))
		var shield_hit: bool = bool(hit.get("shield_hit", false))
		var ambush_bonus: bool = bool(hit.get("ambush_bonus", false))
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

	# 8. Update Ship Visuals, Space Environment, Cockpit Panels, Audio & HUD
	var throttle: float = float(flight_state.get("throttle", 0.0))
	var speed: float = float(flight_state.get("speed", 0.0))
	var is_boosting: bool = bool(flight_state.get("is_boosting", false))
	var engine_throttle := 0.0 if _player_mode != GameConfig.PlayerMode.FLIGHT else throttle

	_tie_ship.update_visuals(dt, _cloak_amount, engine_throttle, is_boosting, _fire_flash)
	_space_env.update_environment(
		dt,
		active_player_pos,
		flight_state.get("velocity", Vector3.ZERO) if _player_mode == GameConfig.PlayerMode.FLIGHT else Vector3.ZERO,
		is_boosting and _player_mode == GameConfig.PlayerMode.FLIGHT
	)

	var ship_inv := _ship_root.global_transform.affine_inverse()
	var sd_rel := ship_inv * _space_env.get_star_destroyer_position()
	var stn_world := _station.get_station_position()
	var stn_rel := ship_inv * stn_world
	var stn_dist := _ship_root.global_position.distance_to(stn_world)

	var stn_in_front := false
	var stn_screen := Vector2.ZERO
	if active_cam != null:
		stn_in_front = not active_cam.is_position_behind(stn_world)
		stn_screen = active_cam.unproject_position(stn_world)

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
		"throttle": engine_throttle,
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
		"kills": _kills,
		"ambush_kills": _ambush_kills,
		"active_targets": _target_arena.get_active_count(),
		"total_wave_targets": _target_arena.get_total_wave_count(),
		"ambush_window": _ambush_window,
		"muted": _sound.is_muted(),
		"targets_radar": radar_targets,
		"star_destroyer_rel": sd_rel,
		"station_rel": stn_rel,
		"station_distance": stn_dist,
		"gear_deployed": _flight.is_gear_deployed(),
		"gear_amount": _tie_ship.get_gear_amount(),
		"in_approach": bool(station_info.get("in_approach", false)),
		"in_hangar": bool(station_info.get("in_hangar", false)),
		"is_landed": _player_mode == GameConfig.PlayerMode.LANDED,
		"hatch_amount": _hatch_amount,
		"pad_local_offset": station_info.get("pad_local_offset", Vector3.ZERO),
		"altitude_above_deck": float(station_info.get("altitude_above_deck", 99.0)),
		"vertical_speed": float(flight_state.get("vertical_speed", 0.0)),
		"pitch_deg": float(flight_state.get("pitch_deg", 0.0)),
		"roll_deg": float(flight_state.get("roll_deg", 0.0)),
		"alignment_ok": bool(station_info.get("alignment_ok", false)),
		"has_lock": not locked_target.is_empty(),
		"lock_distance": float(locked_target.get("distance", 0.0)),
		"hit_flash": _hit_flash,
	})

	_sound.update_engine(
		dt,
		engine_throttle,
		clampf(speed / 115.0, 0.0, 2.0),
		is_boosting,
		_cloak_amount,
		_started and _player_mode == GameConfig.PlayerMode.FLIGHT
	)

	var mouse_cap: bool = _pilot.is_mouse_captured() if _player_mode == GameConfig.PlayerMode.ON_FOOT else bool(flight_state.get("mouse_captured", true))

	_hud.update_hud({
		"started": _started,
		"show_help": _show_help,
		"muted": _sound.is_muted(),
		"player_mode": _player_mode,
		"camera_mode": _camera_mode,
		"fire_mode": _fire_mode,
		"speed": speed,
		"throttle": engine_throttle,
		"is_boosting": is_boosting,
		"boost_energy": flight_state.get("boost_energy", 100.0),
		"weapon_energy": _weapon_energy,
		"cloak_active": _cloak_active,
		"cloak_amount": _cloak_amount,
		"cloak_energy": _cloak_energy,
		"ambush_window": _ambush_window,
		"aim_ndc": aim_ndc,
		"mouse_captured": mouse_cap,
		"gear_deployed": _flight.is_gear_deployed(),
		"is_landed": _player_mode == GameConfig.PlayerMode.LANDED,
		"in_approach": bool(station_info.get("in_approach", false)),
		"in_hangar": bool(station_info.get("in_hangar", false)),
		"altitude_above_deck": float(station_info.get("altitude_above_deck", 99.0)),
		"station_screen_pos": stn_screen,
		"station_in_front": stn_in_front,
		"station_distance": stn_dist,
		"can_board_ship": can_board_ship,
		"score": _score,
		"kills": _kills,
		"ambush_kills": _ambush_kills,
		"wave": current_wave,
		"active_targets": _target_arena.get_active_count(),
		"total_wave_targets": _target_arena.get_total_wave_count(),
		"targets": targets_snap,
		"locked_target": locked_target,
	})


func _compute_aim_point(_cam: Camera3D, boresight_screen: Vector2, locked_target: Dictionary) -> Vector3:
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
