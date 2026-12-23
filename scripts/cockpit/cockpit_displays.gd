class_name CockpitDisplays
extends Node3D

## High-Resolution Live Diegetic Cockpit SubViewport MFD Displays for TIE/ph Phantom:
## 1. Center Imperial Tactical 3D Radar + Precision Pad 01 Landing Alignment Scope (512x320)
## 2. Left Armament & Propulsion MFD (5-Cannon Tri-Wing Schematic, Speed, 50% Agility Detent) (512x320)
## 3. Right Stygium Core & Systems Diagnostics MFD (Dual-Harmonic Scope, Cloak, Gear, STN Dist) (512x320)
## 4. Overhead Canopy Tactical Annunciator Display (Wave, Score, Mode Banner, Gear/Hatch/Audio) (512x112)

const SCREEN_RES := Vector2i(512, 320)
const OVERHEAD_RES := Vector2i(512, 112)

## Shared screen placement constants (used by CockpitInterior for exact bezel alignment)
const CENTER_MFD_POS := Vector3(0.0, -0.02, -0.645)
const CENTER_MFD_ROT := Vector3(-18.0, 0.0, 0.0)
const CENTER_MFD_SIZE := Vector2(0.34, 0.20)

const SIDE_MFD_POS_X: float = 0.365
const SIDE_MFD_POS_Y: float = -0.075
const SIDE_MFD_POS_Z: float = -0.565
const SIDE_MFD_ROT_X: float = -22.0
const SIDE_MFD_ROT_Y: float = 30.0
const SIDE_MFD_SIZE := Vector2(0.28, 0.185)

const OVERHEAD_MFD_POS := Vector3(0.0, 0.56, -0.78)
const OVERHEAD_MFD_ROT := Vector3(24.0, 0.0, 0.0)
const OVERHEAD_MFD_SIZE := Vector2(0.46, 0.10)

var _radar_vp: SubViewport
var _armament_vp: SubViewport
var _cloak_vp: SubViewport
var _overhead_vp: SubViewport

var _radar_ctrl: RadarScreenControl
var _armament_ctrl: ArmamentScreenControl
var _cloak_ctrl: CloakDiagScreenControl
var _overhead_ctrl: OverheadStatusControl

var _radar_mat: StandardMaterial3D
var _armament_mat: StandardMaterial3D
var _cloak_mat: StandardMaterial3D
var _overhead_mat: StandardMaterial3D

var _displays_active: bool = true
var _elapsed: float = 0.0


func _ready() -> void:
	name = "CockpitDisplays"
	_build_displays()


func _build_displays() -> void:
	# 1. Center Imperial Tactical Radar + Precision Landing Alignment Scope
	_radar_ctrl = RadarScreenControl.new()
	var radar_pack: Dictionary = _create_screen(
		"CenterRadarScreen",
		_radar_ctrl,
		CENTER_MFD_POS,
		CENTER_MFD_ROT,
		CENTER_MFD_SIZE,
		SCREEN_RES
	)
	_radar_vp = radar_pack["viewport"] as SubViewport
	_radar_mat = radar_pack["material"] as StandardMaterial3D

	# 2. Left Armament & Propulsion MFD
	_armament_ctrl = ArmamentScreenControl.new()
	var arm_pack: Dictionary = _create_screen(
		"LeftArmamentScreen",
		_armament_ctrl,
		Vector3(-SIDE_MFD_POS_X, SIDE_MFD_POS_Y, SIDE_MFD_POS_Z),
		Vector3(SIDE_MFD_ROT_X, SIDE_MFD_ROT_Y, 0.0),
		SIDE_MFD_SIZE,
		SCREEN_RES
	)
	_armament_vp = arm_pack["viewport"] as SubViewport
	_armament_mat = arm_pack["material"] as StandardMaterial3D

	# 3. Right Stygium Core & Systems Diagnostics MFD
	_cloak_ctrl = CloakDiagScreenControl.new()
	var cloak_pack: Dictionary = _create_screen(
		"RightCloakDiagScreen",
		_cloak_ctrl,
		Vector3(SIDE_MFD_POS_X, SIDE_MFD_POS_Y, SIDE_MFD_POS_Z),
		Vector3(SIDE_MFD_ROT_X, -SIDE_MFD_ROT_Y, 0.0),
		SIDE_MFD_SIZE,
		SCREEN_RES
	)
	_cloak_vp = cloak_pack["viewport"] as SubViewport
	_cloak_mat = cloak_pack["material"] as StandardMaterial3D

	# 4. Overhead Canopy Tactical Annunciator Display
	_overhead_ctrl = OverheadStatusControl.new()
	var overhead_pack: Dictionary = _create_screen(
		"OverheadStatusScreen",
		_overhead_ctrl,
		OVERHEAD_MFD_POS,
		OVERHEAD_MFD_ROT,
		OVERHEAD_MFD_SIZE,
		OVERHEAD_RES
	)
	_overhead_vp = overhead_pack["viewport"] as SubViewport
	_overhead_mat = overhead_pack["material"] as StandardMaterial3D

	set_displays_active(_displays_active)


func _create_screen(
	screen_name: String,
	drawer: Control,
	pos: Vector3,
	rot_deg: Vector3,
	quad_size: Vector2,
	resolution: Vector2i
) -> Dictionary:
	var vp := SubViewport.new()
	vp.name = screen_name + "Viewport"
	vp.size = resolution
	vp.transparent_bg = false
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.msaa_2d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(vp)

	drawer.name = screen_name + "Drawer"
	drawer.position = Vector2.ZERO
	drawer.size = Vector2(resolution)
	drawer.custom_minimum_size = Vector2(resolution)
	vp.add_child(drawer)

	var quad := QuadMesh.new()
	quad.size = quad_size

	var mat := StandardMaterial3D.new()
	mat.resource_local_to_scene = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = vp.get_texture()
	mat.albedo_color = Color(1.12, 1.12, 1.12, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	mat.cull_mode = BaseMaterial3D.CULL_BACK

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = screen_name
	mesh_inst.mesh = quad
	mesh_inst.material_override = mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_inst.position = pos
	mesh_inst.rotation_degrees = rot_deg
	add_child(mesh_inst)

	return {
		"viewport": vp,
		"material": mat,
		"mesh": mesh_inst,
	}


func set_displays_active(active: bool) -> void:
	_displays_active = active
	var mode: SubViewport.UpdateMode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	if _radar_vp != null:
		_radar_vp.render_target_update_mode = mode
	if _armament_vp != null:
		_armament_vp.render_target_update_mode = mode
	if _cloak_vp != null:
		_cloak_vp.render_target_update_mode = mode
	if _overhead_vp != null:
		_overhead_vp.render_target_update_mode = mode
	if active:
		if _radar_ctrl != null:
			_radar_ctrl.queue_redraw()
		if _armament_ctrl != null:
			_armament_ctrl.queue_redraw()
		if _cloak_ctrl != null:
			_cloak_ctrl.queue_redraw()
		if _overhead_ctrl != null:
			_overhead_ctrl.queue_redraw()


func update_displays(delta: float, state: Dictionary) -> void:
	if not _displays_active:
		return

	_elapsed += delta

	var cloak_amount: float = clampf(_get_float(state, "cloak_amount", 0.0), 0.0, 1.0)
	var cloak_active: bool = _get_bool(state, "cloak_active", false)
	var cloak_energy: float = _norm_stat(_get_float(state, "cloak_energy", 1.0))
	var weapon_energy: float = _norm_stat(_get_float(state, "weapon_energy", 1.0))
	var boost_energy: float = _norm_stat(_get_float(state, "boost_energy", 1.0))
	var throttle: float = clampf(_get_float(state, "throttle", 0.5), 0.0, 1.0)
	var speed: float = _get_float(state, "speed", 0.0)
	var is_boosting: bool = _get_bool(state, "is_boosting", false)
	var fire_mode: int = _get_int(state, "fire_mode", GameConfig.FireMode.ALTERNATING)
	var fire_flash: float = clampf(_get_float(state, "fire_flash", 0.0), 0.0, 1.0)
	var fired_cannons: Array = _get_array(state, "fired_cannons")
	var hull: float = _norm_stat(_get_float(state, "hull", 1.0))
	var shields: float = _norm_stat(_get_float(state, "shields", 1.0))
	var score: int = _get_int(state, "score", 0)
	var wave: int = _get_int(state, "wave", 1)
	var targets_radar: Array = _get_array(state, "targets_radar")
	var sd_raw: Variant = state.get("star_destroyer_rel", null)
	var has_sd: bool = sd_raw is Vector3 and (sd_raw as Vector3).length_squared() > 0.01
	var sd_rel: Vector3 = (sd_raw as Vector3) if has_sd else Vector3.ZERO
	var has_lock: bool = _get_bool(state, "has_lock", false)
	var lock_distance: float = _get_float(state, "lock_distance", 0.0)
	var hit_flash: float = clampf(_get_float(state, "hit_flash", 0.0), 0.0, 1.0)

	# New docking, station, tactical & audio state keys (safely defaulted)
	var stn_raw: Variant = state.get("station_rel", null)
	var has_station: bool = stn_raw is Vector3 and (stn_raw as Vector3).length_squared() > 0.01
	var station_rel: Vector3 = (stn_raw as Vector3) if has_station else Vector3.ZERO
	var stn_dist_raw: float = _get_float(state, "station_distance", -1.0)
	var station_distance: float = stn_dist_raw if stn_dist_raw >= 0.0 else (station_rel.length() if has_station else -1.0)

	var gear_deployed: bool = _get_bool(state, "gear_deployed", false)
	var gear_amount: float = clampf(_get_float(state, "gear_amount", 1.0 if gear_deployed else 0.0), 0.0, 1.0)
	var in_approach: bool = _get_bool(state, "in_approach", false)
	var in_hangar: bool = _get_bool(state, "in_hangar", false)
	var is_landed: bool = _get_bool(state, "is_landed", false)
	var hatch_amount: float = clampf(_get_float(state, "hatch_amount", 0.0), 0.0, 1.0)
	var pad_local_offset: Vector3 = _get_vec3(state, "pad_local_offset", Vector3.ZERO)
	var altitude_above_deck: float = _get_float(state, "altitude_above_deck", 0.0)
	var vertical_speed: float = _get_float(state, "vertical_speed", 0.0)
	var pitch_deg: float = _get_float(state, "pitch_deg", 0.0)
	var roll_deg: float = _get_float(state, "roll_deg", 0.0)
	var alignment_ok: bool = _get_bool(state, "alignment_ok", false)
	var kills: int = _get_int(state, "kills", 0)
	var ambush_kills: int = _get_int(state, "ambush_kills", 0)
	var active_targets: int = _get_int(state, "active_targets", targets_radar.size())
	var total_wave_targets: int = _get_int(state, "total_wave_targets", maxi(active_targets, 0))
	var ambush_window: float = maxf(_get_float(state, "ambush_window", 0.0), 0.0)
	var muted: bool = _get_bool(state, "muted", false)

	# Restrained diegetic screen brightness (clean & crisp under 1.85 glow threshold)
	var gain: float = 1.12 + cloak_amount * 0.09 + hit_flash * 0.10
	var tint := Color(gain, gain, gain, 1.0)
	if _radar_mat != null:
		_radar_mat.albedo_color = tint
	if _armament_mat != null:
		_armament_mat.albedo_color = tint
	if _cloak_mat != null:
		_cloak_mat.albedo_color = tint
	if _overhead_mat != null:
		_overhead_mat.albedo_color = tint

	if _radar_ctrl != null:
		_radar_ctrl.elapsed = _elapsed
		_radar_ctrl.cloak_amount = cloak_amount
		_radar_ctrl.targets_radar = targets_radar
		_radar_ctrl.has_star_destroyer = has_sd
		_radar_ctrl.star_destroyer_rel = sd_rel
		_radar_ctrl.has_station = has_station
		_radar_ctrl.station_rel = station_rel
		_radar_ctrl.station_distance = station_distance
		_radar_ctrl.has_lock = has_lock
		_radar_ctrl.lock_distance = lock_distance
		_radar_ctrl.hit_flash = hit_flash
		_radar_ctrl.gear_deployed = gear_deployed
		_radar_ctrl.in_approach = in_approach
		_radar_ctrl.in_hangar = in_hangar
		_radar_ctrl.is_landed = is_landed
		_radar_ctrl.pad_local_offset = pad_local_offset
		_radar_ctrl.altitude_above_deck = altitude_above_deck
		_radar_ctrl.vertical_speed = vertical_speed
		_radar_ctrl.pitch_deg = pitch_deg
		_radar_ctrl.roll_deg = roll_deg
		_radar_ctrl.alignment_ok = alignment_ok
		_radar_ctrl.queue_redraw()

	if _armament_ctrl != null:
		_armament_ctrl.elapsed = _elapsed
		_armament_ctrl.cloak_amount = cloak_amount
		_armament_ctrl.weapon_energy = weapon_energy
		_armament_ctrl.fire_mode = fire_mode
		_armament_ctrl.speed = speed
		_armament_ctrl.throttle = throttle
		_armament_ctrl.is_boosting = is_boosting
		_armament_ctrl.boost_energy = boost_energy
		_armament_ctrl.hit_flash = hit_flash
		_armament_ctrl.step_cannon_heat(delta, fired_cannons, fire_flash, fire_mode)
		_armament_ctrl.queue_redraw()

	if _cloak_ctrl != null:
		_cloak_ctrl.elapsed = _elapsed
		_cloak_ctrl.cloak_active = cloak_active
		_cloak_ctrl.cloak_amount = cloak_amount
		_cloak_ctrl.cloak_energy = cloak_energy
		_cloak_ctrl.ambush_window = ambush_window
		_cloak_ctrl.hull = hull
		_cloak_ctrl.shields = shields
		_cloak_ctrl.gear_deployed = gear_deployed
		_cloak_ctrl.gear_amount = gear_amount
		_cloak_ctrl.is_landed = is_landed
		_cloak_ctrl.has_station = has_station or station_distance >= 0.0
		_cloak_ctrl.station_distance = station_distance
		_cloak_ctrl.hit_flash = hit_flash
		_cloak_ctrl.queue_redraw()

	if _overhead_ctrl != null:
		_overhead_ctrl.elapsed = _elapsed
		_overhead_ctrl.cloak_active = cloak_active
		_overhead_ctrl.cloak_amount = cloak_amount
		_overhead_ctrl.wave = wave
		_overhead_ctrl.score = score
		_overhead_ctrl.kills = kills
		_overhead_ctrl.ambush_kills = ambush_kills
		_overhead_ctrl.active_targets = active_targets
		_overhead_ctrl.total_wave_targets = total_wave_targets
		_overhead_ctrl.ambush_window = ambush_window
		_overhead_ctrl.has_lock = has_lock
		_overhead_ctrl.lock_distance = lock_distance
		_overhead_ctrl.gear_deployed = gear_deployed
		_overhead_ctrl.gear_amount = gear_amount
		_overhead_ctrl.in_approach = in_approach
		_overhead_ctrl.in_hangar = in_hangar
		_overhead_ctrl.is_landed = is_landed
		_overhead_ctrl.alignment_ok = alignment_ok
		_overhead_ctrl.hatch_amount = hatch_amount
		_overhead_ctrl.muted = muted
		_overhead_ctrl.hit_flash = hit_flash
		_overhead_ctrl.queue_redraw()


static func _norm_stat(value: float) -> float:
	if value > 1.05:
		return clampf(value / 100.0, 0.0, 1.0)
	return clampf(value, 0.0, 1.0)


static func _get_float(d: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = d.get(key, fallback)
	if v is float or v is int:
		return float(v)
	return fallback


static func _get_int(d: Dictionary, key: String, fallback: int) -> int:
	var v: Variant = d.get(key, fallback)
	if v is int or v is float:
		return int(v)
	return fallback


static func _get_bool(d: Dictionary, key: String, fallback: bool) -> bool:
	var v: Variant = d.get(key, fallback)
	if v is bool:
		return v
	if v is int or v is float:
		return float(v) != 0.0
	return fallback


static func _get_vec3(d: Dictionary, key: String, fallback: Vector3) -> Vector3:
	var v: Variant = d.get(key, fallback)
	if v is Vector3:
		return v as Vector3
	return fallback


static func _get_array(d: Dictionary, key: String) -> Array:
	var v: Variant = d.get(key, [])
	if v is Array:
		return v
	if v is PackedInt32Array:
		var out: Array = []
		for item in (v as PackedInt32Array):
			out.append(item)
		return out
	return []


# ==============================================================================
# 1. CENTER SCREEN (512x320): DUAL-MODE TACTICAL 3D RADAR + PRECISION LANDING SCOPE
# ==============================================================================
class RadarScreenControl extends Control:
	var elapsed: float = 0.0
	var cloak_amount: float = 0.0
	var targets_radar: Array = []
	var has_star_destroyer: bool = false
	var star_destroyer_rel: Vector3 = Vector3.ZERO
	var has_station: bool = false
	var station_rel: Vector3 = Vector3.ZERO
	var station_distance: float = -1.0
	var has_lock: bool = false
	var lock_distance: float = 0.0
	var hit_flash: float = 0.0

	# Precision Landing Alignment Mode state
	var gear_deployed: bool = false
	var in_approach: bool = false
	var in_hangar: bool = false
	var is_landed: bool = false
	var pad_local_offset: Vector3 = Vector3.ZERO
	var altitude_above_deck: float = 0.0
	var vertical_speed: float = 0.0
	var pitch_deg: float = 0.0
	var roll_deg: float = 0.0
	var alignment_ok: bool = false

	const RADAR_RANGE: float = 520.0
	const CENTER := Vector2(256.0, 174.0)
	const RX: float = 178.0
	const RY: float = 92.0

	func _draw() -> void:
		var landing_mode: bool = gear_deployed and (in_approach or in_hangar or is_landed)
		if landing_mode:
			_draw_landing_scope()
		else:
			_draw_tactical_radar()

	func _draw_tactical_radar() -> void:
		var font: Font = ThemeDB.fallback_font
		var c: float = clampf(cloak_amount, 0.0, 1.0)
		var stealth_on: bool = c > 0.1

		# Imperial Red/Amber -> Stygium Electric Cyan palette morph
		var bg_col: Color = Color(0.022, 0.007, 0.009).lerp(Color(0.005, 0.018, 0.032), c)
		var primary: Color = Color(1.0, 0.30, 0.14).lerp(Color(0.16, 0.94, 1.0), c)
		var accent: Color = Color(1.0, 0.70, 0.24).lerp(Color(0.58, 0.98, 1.0), c)
		var grid_col: Color = Color(0.84, 0.22, 0.12, 0.42).lerp(Color(0.12, 0.80, 0.98, 0.44), c)
		var grid_dim: Color = Color(0.58, 0.15, 0.09, 0.22).lerp(Color(0.08, 0.54, 0.72, 0.24), c)
		var micro_col: Color = Color(primary.r, primary.g, primary.b, 0.58)

		draw_rect(Rect2(Vector2.ZERO, size), bg_col, true)

		# Subtle holographic scanlines (3px pitch)
		var scan_col := Color(0.0, 0.0, 0.0, 0.18)
		for y_px in range(0, int(size.y), 3):
			draw_line(Vector2(0.0, float(y_px)), Vector2(size.x, float(y_px)), scan_col, 1.0)

		# Outer tactical border + double corner registration brackets
		var border_col: Color = primary.lerp(Color(1.0, 0.16, 0.14), hit_flash * 0.85)
		draw_rect(Rect2(4.0, 4.0, size.x - 8.0, size.y - 8.0), Color(border_col.r, border_col.g, border_col.b, 0.42), false, 1.5)
		_draw_corner_brackets(Rect2(7.0, 7.0, size.x - 14.0, size.y - 14.0), 16.0, border_col)

		# Top header strip
		draw_rect(Rect2(10.0, 10.0, size.x - 20.0, 26.0), Color(primary.r, primary.g, primary.b, 0.13), true)
		draw_line(Vector2(10.0, 36.0), Vector2(size.x - 10.0, 36.0), Color(primary.r, primary.g, primary.b, 0.42), 1.2)
		var title_txt: String = "STYG-SCOPE // PHANTOM CLOAK" if stealth_on else "IMP TAC-SCOPE // SFS MK.IV"
		draw_string(font, Vector2(18.0, 28.0), title_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, accent)

		if stealth_on:
			var pulse: float = 0.68 + 0.32 * sin(elapsed * 7.0)
			var pill_rect := Rect2(336.0, 13.0, 158.0, 20.0)
			draw_rect(pill_rect, Color(0.08, 0.88, 1.0, 0.22 * pulse), true)
			draw_rect(pill_rect, Color(0.28, 0.96, 1.0, 0.92), false, 1.4)
			draw_string(font, Vector2(348.0, 27.5), "STEALTH ACTIVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.78, 1.0, 1.0))
		else:
			draw_string(font, Vector2(400.0, 28.0), "RNG 520M", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, primary)

		# Decorative Imperial micro-telemetry flanks
		var azm_val: int = int(fmod(elapsed * 32.0, 360.0))
		draw_string(font, Vector2(14.0, 56.0), "SEC 04-K", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)
		draw_string(font, Vector2(14.0, 70.0), "SWP %03d" % azm_val, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)
		draw_string(font, Vector2(14.0, 252.0), "IFF IMP", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)
		draw_string(font, Vector2(14.0, 266.0), "BUS 94.2", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)

		draw_string(font, Vector2(442.0, 56.0), "GAIN 1.8", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)
		draw_string(font, Vector2(442.0, 70.0), "ELV +/-", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)
		for bar_i in range(5):
			var lvl: float = 0.35 + 0.55 * absf(sin(elapsed * (2.6 + float(bar_i) * 0.7) + float(bar_i)))
			var bx: float = 446.0 + float(bar_i) * 10.0
			var bh: float = 22.0 * lvl
			draw_rect(Rect2(bx, 266.0 - bh, 6.0, bh), Color(primary.r, primary.g, primary.b, 0.55), true)

		# Forward sensor cone fill
		var cone_pts := PackedVector2Array()
		cone_pts.append(CENTER)
		var cone_half_ang: float = deg_to_rad(28.0)
		for i in range(13):
			var t: float = float(i) / 12.0
			var a: float = -PI * 0.5 - cone_half_ang + t * (cone_half_ang * 2.0)
			cone_pts.append(CENTER + Vector2(cos(a) * RX, sin(a) * RY))
		draw_colored_polygon(cone_pts, Color(primary.r, primary.g, primary.b, 0.10))

		# Concentric 3D elliptical radar rings
		_draw_ellipse(CENTER, RX * 0.33, RY * 0.33, grid_dim, 1.1)
		_draw_ellipse(CENTER, RX * 0.66, RY * 0.66, grid_col, 1.3)
		_draw_ellipse(CENTER, RX, RY, Color(primary.r, primary.g, primary.b, 0.78), 1.8)

		# Degree azimuth ticks around outer perimeter
		for t_i in range(24):
			var ang: float = float(t_i) * (TAU / 24.0)
			var major: bool = (t_i % 6 == 0)
			var r_mul: float = 0.93 if major else 0.96
			var p_in := CENTER + Vector2(cos(ang) * RX * r_mul, sin(ang) * RY * r_mul)
			var p_out := CENTER + Vector2(cos(ang) * RX, sin(ang) * RY)
			draw_line(p_in, p_out, Color(accent.r, accent.g, accent.b, 0.62 if major else 0.32), 1.4 if major else 1.0, true)

		# Diagonal spokes + cardinal crosshairs + firing cone bounds
		for diag_i in range(4):
			var da: float = PI * 0.25 + float(diag_i) * PI * 0.5
			draw_line(CENTER, CENTER + Vector2(cos(da) * RX, sin(da) * RY), grid_dim, 1.0, true)

		draw_line(CENTER - Vector2(RX + 12.0, 0.0), CENTER + Vector2(RX + 12.0, 0.0), grid_col, 1.2, true)
		draw_line(CENTER - Vector2(0.0, RY + 10.0), CENTER + Vector2(0.0, RY + 10.0), grid_col, 1.2, true)

		var left_cone := CENTER + Vector2(cos(-PI * 0.5 - cone_half_ang) * RX, sin(-PI * 0.5 - cone_half_ang) * RY)
		var right_cone := CENTER + Vector2(cos(-PI * 0.5 + cone_half_ang) * RX, sin(-PI * 0.5 + cone_half_ang) * RY)
		draw_line(CENTER, left_cone, Color(accent.r, accent.g, accent.b, 0.58), 1.4, true)
		draw_line(CENTER, right_cone, Color(accent.r, accent.g, accent.b, 0.58), 1.4, true)

		# Fading radar sweep beam
		var sweep_ang: float = fmod(elapsed * 2.15, TAU) - PI * 0.5
		var trail_span: float = deg_to_rad(54.0)
		var trail_steps: int = 12
		for w_i in range(trail_steps):
			var f0: float = float(w_i) / float(trail_steps)
			var f1: float = float(w_i + 1) / float(trail_steps)
			var a0: float = sweep_ang - f0 * trail_span
			var a1: float = sweep_ang - f1 * trail_span
			var fade: float = pow(1.0 - f0, 2.2) * 0.20
			var wedge := PackedVector2Array([
				CENTER,
				CENTER + Vector2(cos(a0) * RX, sin(a0) * RY),
				CENTER + Vector2(cos(a1) * RX, sin(a1) * RY),
			])
			draw_colored_polygon(wedge, Color(accent.r, accent.g, accent.b, fade))

		var sweep_end := CENTER + Vector2(cos(sweep_ang) * RX, sin(sweep_ang) * RY)
		draw_line(CENTER, sweep_end, Color(accent.r, accent.g, accent.b, 0.72), 1.6, true)

		# Cardinal labels
		draw_string(font, Vector2(CENTER.x - 14.0, CENTER.y - RY - 14.0), "FWD", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, accent)
		draw_string(font, Vector2(CENTER.x + RX + 15.0, CENTER.y + 4.0), "STBD", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)
		draw_string(font, Vector2(CENTER.x - RX - 44.0, CENTER.y + 4.0), "PORT", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)

		# Plot Imperial Star Destroyer (crisp wedge silhouette + ISD badge)
		if has_star_destroyer:
			var sd_proj: Dictionary = _project_rel(star_destroyer_rel, RADAR_RANGE * 1.45)
			var sd_base: Vector2 = sd_proj["base"]
			var sd_blip: Vector2 = sd_proj["blip"]
			draw_line(sd_base, sd_blip, Color(0.55, 0.84, 1.0, 0.68), 1.5, true)
			draw_circle(sd_base, 2.5, Color(0.55, 0.84, 1.0, 0.75))
			var isd_poly := PackedVector2Array([
				sd_blip + Vector2(0.0, -12.5),
				sd_blip + Vector2(-9.0, 8.5),
				sd_blip + Vector2(-2.5, 6.2),
				sd_blip + Vector2(0.0, 8.2),
				sd_blip + Vector2(2.5, 6.2),
				sd_blip + Vector2(9.0, 8.5),
			])
			draw_colored_polygon(isd_poly, Color(0.42, 0.78, 1.0, 0.88))
			var isd_out := PackedVector2Array(isd_poly)
			isd_out.append(isd_poly[0])
			draw_polyline(isd_out, Color(0.94, 0.98, 1.0, 0.96), 1.5, true)
			var tag_x: float = clampf(sd_blip.x + 11.0, 14.0, size.x - 42.0)
			var tag_y: float = clampf(sd_blip.y - 4.0, 52.0, size.y - 44.0)
			var tag_pos := Vector2(tag_x, tag_y)
			draw_rect(Rect2(tag_pos - Vector2(2.0, 10.0), Vector2(28.0, 13.0)), Color(0.06, 0.16, 0.28, 0.85), true)
			draw_rect(Rect2(tag_pos - Vector2(2.0, 10.0), Vector2(28.0, 13.0)), Color(0.55, 0.86, 1.0, 0.80), false, 1.0)
			draw_string(font, tag_pos + Vector2(1.0, 0.0), "ISD", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.84, 0.96, 1.0))

		# Plot Imperial Orbital Space Station (glowing cyan-white octagon docking icon + STN distance badge)
		if has_station:
			var stn_proj: Dictionary = _project_rel(station_rel, RADAR_RANGE * 1.45)
			var stn_base: Vector2 = stn_proj["base"]
			var stn_blip: Vector2 = stn_proj["blip"]
			var stn_col := Color(0.52, 0.98, 1.0, 0.94)
			var stn_pulse: float = 0.75 + 0.25 * sin(elapsed * 5.0)
			draw_line(stn_base, stn_blip, Color(0.45, 0.95, 1.0, 0.72), 1.6, true)
			draw_circle(stn_base, 2.8, Color(0.52, 0.98, 1.0, 0.80))

			# Glowing outer docking ring + convex octagon station hull
			draw_arc(stn_blip, 12.0 + stn_pulse * 1.5, 0.0, TAU, 24, Color(0.45, 0.98, 1.0, 0.38 * stn_pulse), 1.4, true)
			var oct_pts := PackedVector2Array()
			for oi in range(8):
				var oa: float = (float(oi) / 8.0) * TAU + PI / 8.0
				oct_pts.append(stn_blip + Vector2(cos(oa) * 9.2, sin(oa) * 9.2))
			draw_colored_polygon(oct_pts, Color(0.24, 0.86, 0.98, 0.44))
			var oct_out := PackedVector2Array(oct_pts)
			oct_out.append(oct_pts[0])
			draw_polyline(oct_out, Color(0.88, 1.0, 1.0, 0.98), 1.8, true)
			# Inner docking bay aperture slot
			draw_rect(Rect2(stn_blip - Vector2(4.2, 2.2), Vector2(8.4, 4.4)), Color(0.92, 1.0, 1.0, 0.96), true)

			var dist_m: int = int(roundf(maxf(station_distance if station_distance >= 0.0 else station_rel.length(), 0.0)))
			var stn_txt: String = "STN %dM" % dist_m
			var badge_w: float = 58.0
			var bx: float = clampf(stn_blip.x + 13.0, 14.0, size.x - badge_w - 14.0)
			var by: float = clampf(stn_blip.y + 4.0, 52.0, size.y - 44.0)
			draw_rect(Rect2(bx - 2.0, by - 10.0, badge_w, 13.0), Color(0.04, 0.16, 0.22, 0.90), true)
			draw_rect(Rect2(bx - 2.0, by - 10.0, badge_w, 13.0), stn_col, false, 1.1)
			draw_string(font, Vector2(bx + 1.0, by), stn_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.88, 1.0, 1.0))

		# Plot all radar targets with elevation stalks, floor ticks & lock brackets
		var target_count: int = targets_radar.size()
		for item in targets_radar:
			if not (item is Dictionary):
				continue
			var td: Dictionary = item as Dictionary
			var rel_v: Variant = td.get("rel_pos", Vector3.ZERO)
			if not (rel_v is Vector3):
				continue
			var rel: Vector3 = rel_v as Vector3
			var kind: int = int(td.get("kind", GameConfig.TargetKind.DRONE))
			var is_locked: bool = bool(td.get("locked", td.get("is_locked", false)))

			var proj: Dictionary = _project_rel(rel, RADAR_RANGE)
			var base_pt: Vector2 = proj["base"]
			var blip_pt: Vector2 = proj["blip"]
			var clamped: bool = bool(proj["clamped"])

			var icon_col: Color = _kind_color(kind)
			if clamped:
				icon_col.a = 0.72

			var stalk_col := Color(icon_col.r, icon_col.g, icon_col.b, 0.62)
			draw_line(base_pt, blip_pt, stalk_col, 1.4, true)
			draw_line(base_pt - Vector2(3.5, 0.0), base_pt + Vector2(3.5, 0.0), Color(icon_col.r, icon_col.g, icon_col.b, 0.72), 1.2, true)
			draw_circle(base_pt, 2.0, Color(icon_col.r, icon_col.g, icon_col.b, 0.75))

			_draw_target_icon(blip_pt, kind, icon_col)

			if is_locked:
				var l_pulse: float = 0.74 + 0.26 * sin(elapsed * 12.0)
				var l_col := Color(0.28, 1.0, 0.48, l_pulse)
				draw_line(CENTER, blip_pt, Color(0.28, 1.0, 0.48, 0.30), 1.3, true)
				_draw_lock_diamond(blip_pt, 13.0 + sin(elapsed * 8.0) * 1.8, l_col)

		# Center player TIE/ph Phantom marker
		var p_tri := PackedVector2Array([
			CENTER + Vector2(0.0, -8.5),
			CENTER + Vector2(-7.2, 6.2),
			CENTER + Vector2(0.0, 2.8),
			CENTER + Vector2(7.2, 6.2),
		])
		draw_colored_polygon(p_tri, Color(0.95, 0.98, 1.0, 0.96))
		draw_arc(CENTER, 10.5, 0.0, TAU, 24, Color(accent.r, accent.g, accent.b, 0.35), 1.0, true)

		# Bottom telemetry footer
		draw_rect(Rect2(10.0, size.y - 34.0, size.x - 20.0, 24.0), Color(primary.r, primary.g, primary.b, 0.12), true)
		draw_line(Vector2(10.0, size.y - 34.0), Vector2(size.x - 10.0, size.y - 34.0), Color(primary.r, primary.g, primary.b, 0.38), 1.2)
		draw_string(font, Vector2(18.0, size.y - 17.0), "CONTACTS: %02d" % target_count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, accent)

		if (in_approach or in_hangar) and not gear_deployed:
			var cue_pulse: float = 0.65 + 0.35 * sin(elapsed * 7.5)
			draw_string(font, Vector2(214.0, size.y - 17.0), "[G] GEAR FOR PAD SCOPE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.45, 0.98, 1.0, cue_pulse))
		elif has_lock:
			var lck_str: String = "TARGET LOCK // %dM" % int(roundf(maxf(lock_distance, 0.0)))
			draw_string(font, Vector2(286.0, size.y - 17.0), lck_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.32, 1.0, 0.52))
		else:
			draw_string(font, Vector2(342.0, size.y - 17.0), "ACTIVE SCAN...", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, primary)

		if hit_flash > 0.05:
			draw_rect(Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0), Color(1.0, 0.16, 0.12, hit_flash * 0.72), false, 4.0)

	# --------------------------------------------------------------------------
	# PRECISION IMPERIAL PAD 01 LANDING ALIGNMENT SCOPE (512x320)
	# --------------------------------------------------------------------------
	func _draw_landing_scope() -> void:
		var font: Font = ThemeDB.fallback_font
		var pad_planar_dist: float = Vector2(pad_local_offset.x, pad_local_offset.z).length()
		var aligned_visual: bool = is_landed or alignment_ok or (in_hangar and pad_planar_dist < 3.6)

		var bg_col := Color(0.006, 0.018, 0.024)
		var cyan_col := Color(0.24, 0.92, 1.0)
		var ok_col := Color(0.24, 1.0, 0.52)
		var warn_col := Color(1.0, 0.74, 0.22)
		var danger_col := Color(1.0, 0.26, 0.18)
		var frame_col: Color = ok_col if (is_landed or aligned_visual) else cyan_col
		var ship_col: Color = ok_col if aligned_visual else warn_col

		draw_rect(Rect2(Vector2.ZERO, size), bg_col, true)
		for y_px in range(0, int(size.y), 3):
			draw_line(Vector2(0.0, float(y_px)), Vector2(size.x, float(y_px)), Color(0.0, 0.0, 0.0, 0.18), 1.0)

		draw_rect(Rect2(4.0, 4.0, size.x - 8.0, size.y - 8.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.52), false, 1.5)
		_draw_corner_brackets(Rect2(7.0, 7.0, size.x - 14.0, size.y - 14.0), 16.0, frame_col)

		# Header strip
		draw_rect(Rect2(10.0, 10.0, size.x - 20.0, 26.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.14), true)
		draw_line(Vector2(10.0, 36.0), Vector2(size.x - 10.0, 36.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.45), 1.2)
		draw_string(font, Vector2(18.0, 28.0), "DOCKING // PAD 01 ALIGN", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.84, 0.98, 1.0))

		var hdr_txt: String
		var hdr_col: Color
		if is_landed:
			hdr_txt = "MAG-LOCKED"
			hdr_col = ok_col
		elif aligned_visual:
			hdr_txt = "PAD ALIGNED"
			hdr_col = ok_col
		else:
			hdr_txt = "ALIGN PAD 01"
			hdr_col = warn_col

		var hdr_pill := Rect2(362.0, 13.0, 134.0, 20.0)
		var hdr_pulse: float = 0.72 + 0.28 * sin(elapsed * 7.0)
		draw_rect(hdr_pill, Color(hdr_col.r, hdr_col.g, hdr_col.b, 0.20 * hdr_pulse), true)
		draw_rect(hdr_pill, Color(hdr_col.r, hdr_col.g, hdr_col.b, 0.92), false, 1.4)
		draw_string(font, Vector2(hdr_pill.position.x, 27.5), hdr_txt, HORIZONTAL_ALIGNMENT_CENTER, hdr_pill.size.x, 12, hdr_col)

		# ----------------------------------------------------------------------
		# LEFT VERTICAL ALTITUDE TAPE (ALT)
		# ----------------------------------------------------------------------
		var alt_box := Rect2(14.0, 44.0, 82.0, 232.0)
		draw_rect(alt_box, Color(0.005, 0.013, 0.018, 0.94), true)
		draw_rect(alt_box, Color(cyan_col.r, cyan_col.g, cyan_col.b, 0.42), false, 1.2)
		draw_string(font, Vector2(alt_box.position.x, 59.0), "ALT (M)", HORIZONTAL_ALIGNMENT_CENTER, alt_box.size.x, 11, Color(0.70, 0.94, 1.0))

		var alt_val: float = 0.0 if is_landed else maxf(altitude_above_deck, 0.0)
		var alt_col: Color = ok_col if (is_landed or (alt_val < 3.5 and aligned_visual)) else (warn_col if alt_val < 5.0 else cyan_col)
		draw_rect(Rect2(alt_box.position.x + 5.0, 64.0, alt_box.size.x - 10.0, 24.0), Color(alt_col.r, alt_col.g, alt_col.b, 0.14), true)
		draw_rect(Rect2(alt_box.position.x + 5.0, 64.0, alt_box.size.x - 10.0, 24.0), Color(alt_col.r, alt_col.g, alt_col.b, 0.65), false, 1.1)
		draw_string(font, Vector2(alt_box.position.x + 5.0, 81.5), "%4.1fM" % alt_val, HORIZONTAL_ALIGNMENT_CENTER, alt_box.size.x - 10.0, 15, alt_col)

		var tape_top: float = 96.0
		var tape_bot: float = 252.0
		var tape_h: float = tape_bot - tape_top
		var tape_x: float = alt_box.position.x + 14.0
		var tape_w: float = 22.0
		var max_alt: float = 24.0
		var alt_frac: float = clampf(alt_val / max_alt, 0.0, 1.0)

		draw_rect(Rect2(tape_x, tape_top, tape_w, tape_h), Color(0.015, 0.032, 0.044, 0.95), true)
		draw_rect(Rect2(tape_x, tape_top, tape_w, tape_h), Color(cyan_col.r, cyan_col.g, cyan_col.b, 0.34), false, 1.0)

		# Filled altitude column from deck baseline upward
		var fill_h: float = tape_h * alt_frac
		if fill_h > 1.0:
			draw_rect(Rect2(tape_x + 2.0, tape_bot - fill_h, tape_w - 4.0, fill_h), Color(alt_col.r, alt_col.g, alt_col.b, 0.36), true)

		# Altitude graduations (0, 6, 12, 18, 24m)
		for m_i in range(0, 25, 2):
			var frac_m: float = float(m_i) / max_alt
			var ty: float = tape_bot - frac_m * tape_h
			var major: bool = (m_i % 6 == 0)
			var tick_len: float = 10.0 if major else 5.0
			draw_line(Vector2(tape_x + tape_w, ty), Vector2(tape_x + tape_w + tick_len, ty), Color(cyan_col.r, cyan_col.g, cyan_col.b, 0.72 if major else 0.35), 1.2)
			if major:
				draw_string(font, Vector2(tape_x + tape_w + 13.0, ty + 4.0), "%02d" % m_i, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.68, 0.90, 1.0, 0.85))

		# Live altitude pointer triangle
		var cur_y: float = tape_bot - fill_h
		draw_line(Vector2(tape_x - 3.0, cur_y), Vector2(tape_x + tape_w + 6.0, cur_y), alt_col, 2.2)
		var alt_ptr := PackedVector2Array([
			Vector2(tape_x - 1.0, cur_y),
			Vector2(tape_x - 8.0, cur_y - 4.5),
			Vector2(tape_x - 8.0, cur_y + 4.5),
		])
		draw_colored_polygon(alt_ptr, alt_col)

		# TOUCHDOWN deck baseline bar
		draw_line(Vector2(alt_box.position.x + 6.0, tape_bot), Vector2(alt_box.end.x - 6.0, tape_bot), ok_col, 2.2)
		draw_string(font, Vector2(alt_box.position.x, 269.0), "TOUCHDOWN", HORIZONTAL_ALIGNMENT_CENTER, alt_box.size.x, 10, ok_col)

		# ----------------------------------------------------------------------
		# CENTER HOLOGRAPHIC TOP-DOWN LANDING PAD 01 GRID
		# ----------------------------------------------------------------------
		var pad_box := Rect2(104.0, 44.0, 304.0, 232.0)
		var pc := Vector2(pad_box.position.x + pad_box.size.x * 0.5, pad_box.position.y + pad_box.size.y * 0.5)
		draw_rect(pad_box, Color(0.004, 0.014, 0.020, 0.96), true)
		draw_rect(pad_box, Color(frame_col.r, frame_col.g, frame_col.b, 0.52), false, 1.4)

		# Subtle docking deck grid
		var grid_line_col := Color(cyan_col.r, cyan_col.g, cyan_col.b, 0.13)
		for gx in range(1, 8):
			var lx: float = pad_box.position.x + pad_box.size.x * (float(gx) / 8.0)
			draw_line(Vector2(lx, pad_box.position.y + 2.0), Vector2(lx, pad_box.end.y - 2.0), grid_line_col, 1.0)
		for gy in range(1, 6):
			var ly: float = pad_box.position.y + pad_box.size.y * (float(gy) / 6.0)
			draw_line(Vector2(pad_box.position.x + 2.0, ly), Vector2(pad_box.end.x - 2.0, ly), grid_line_col, 1.0)

		# Pad 01 octagonal/rectangular deck apron + corner registration markers
		var apron_rect := Rect2(pc.x - 92.0, pc.y - 76.0, 184.0, 152.0)
		draw_rect(apron_rect, Color(frame_col.r, frame_col.g, frame_col.b, 0.26), false, 1.4)
		_draw_corner_brackets(apron_rect, 14.0, Color(frame_col.r, frame_col.g, frame_col.b, 0.78))

		# Concentric alignment circles (outer approach, mid ring, inner tolerance bullseye)
		draw_arc(pc, 84.0, 0.0, TAU, 48, Color(cyan_col.r, cyan_col.g, cyan_col.b, 0.28), 1.2, true)
		draw_arc(pc, 54.0, 0.0, TAU, 40, Color(frame_col.r, frame_col.g, frame_col.b, 0.44), 1.4, true)
		var inner_ring_col: Color = ok_col if aligned_visual else warn_col
		draw_arc(pc, 26.0, 0.0, TAU, 32, Color(inner_ring_col.r, inner_ring_col.g, inner_ring_col.b, 0.85), 1.8, true)

		# Pad 01 crosshairs
		draw_line(Vector2(pad_box.position.x + 8.0, pc.y), Vector2(pad_box.end.x - 8.0, pc.y), Color(frame_col.r, frame_col.g, frame_col.b, 0.38), 1.2)
		draw_line(Vector2(pc.x, pad_box.position.y + 8.0), Vector2(pc.x, pad_box.end.y - 8.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.38), 1.2)

		# Pad labels & orientation cues
		draw_string(font, Vector2(pad_box.position.x + 8.0, 58.0), "PAD 01 // BAY ALPHA", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.68, 0.94, 1.0, 0.86))
		draw_string(font, Vector2(pc.x - 13.0, pad_box.position.y + 16.0), "FWD", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.72, 0.96, 1.0, 0.78))

		# Plot live moving TIE Phantom silhouette from pad_local_offset.x & .z
		var pad_span_m: float = 14.0
		var raw_dx: float = (pad_local_offset.x / pad_span_m) * 96.0
		var raw_dz: float = (pad_local_offset.z / pad_span_m) * 82.0
		var clamped_dx: float = clampf(raw_dx, -118.0, 118.0)
		var clamped_dz: float = clampf(raw_dz, -86.0, 86.0)
		var ship_pt := pc + Vector2(clamped_dx, clamped_dz)

		# Alignment vector line from ship to pad center
		if ship_pt.distance_to(pc) > 4.0:
			draw_line(ship_pt, pc, Color(ship_col.r, ship_col.g, ship_col.b, 0.52), 1.6, true)

		# Pulsing MAG-LOCK halo when landed or aligned
		if is_landed:
			var lock_r: float = 28.0 + sin(elapsed * 6.0) * 2.5
			draw_arc(ship_pt, lock_r, 0.0, TAU, 32, Color(0.24, 1.0, 0.52, 0.88), 2.2, true)
		elif aligned_visual:
			draw_arc(ship_pt, 24.0, 0.0, TAU, 28, Color(0.24, 1.0, 0.52, 0.45), 1.5, true)

		# Draw clean top-down TIE/ph Phantom tri-wing silhouette (convex parts only)
		_draw_landing_tie_icon(ship_pt, ship_col)

		# Live X / Z offset telemetry readout inside bottom of pad grid
		var off_txt: String = "X:%+5.1fM   Z:%+5.1fM" % [pad_local_offset.x, pad_local_offset.z]
		draw_string(font, Vector2(pad_box.position.x, pad_box.end.y - 7.0), off_txt, HORIZONTAL_ALIGNMENT_CENTER, pad_box.size.x, 11, ship_col)

		# ----------------------------------------------------------------------
		# RIGHT VERTICAL DESCENT RATE (V/S) & PITCH / ROLL LEVEL GAUGES
		# ----------------------------------------------------------------------
		var right_x: float = 416.0
		var right_w: float = 82.0

		# Upper box: V/S Vertical Speed Tape
		var vs_box := Rect2(right_x, 44.0, right_w, 112.0)
		draw_rect(vs_box, Color(0.005, 0.013, 0.018, 0.94), true)
		draw_rect(vs_box, Color(cyan_col.r, cyan_col.g, cyan_col.b, 0.42), false, 1.2)
		draw_string(font, Vector2(right_x, 58.0), "V/S M/S", HORIZONTAL_ALIGNMENT_CENTER, right_w, 11, Color(0.70, 0.94, 1.0))

		var vs_val: float = 0.0 if is_landed else vertical_speed
		var vs_safe: bool = (vs_val >= -4.8 and vs_val <= 2.0)
		var vs_col: Color = ok_col if (is_landed or vs_safe) else (danger_col if vs_val < -6.5 else warn_col)
		draw_string(font, Vector2(right_x, 75.0), "%+4.1f" % vs_val, HORIZONTAL_ALIGNMENT_CENTER, right_w, 14, vs_col)

		var vs_top: float = 82.0
		var vs_bot: float = 148.0
		var vs_mid: float = (vs_top + vs_bot) * 0.5
		var vs_half: float = (vs_bot - vs_top) * 0.5
		var bar_x: float = right_x + 28.0
		var bar_w: float = 24.0
		draw_rect(Rect2(bar_x, vs_top, bar_w, vs_bot - vs_top), Color(0.015, 0.030, 0.042, 0.95), true)
		# Safe gentle descent zone highlight (0 to -4.5 m/s)
		var safe_h: float = vs_half * (4.5 / 10.0)
		draw_rect(Rect2(bar_x + 1.0, vs_mid, bar_w - 2.0, safe_h), Color(0.20, 0.92, 0.48, 0.16), true)
		draw_rect(Rect2(bar_x, vs_top, bar_w, vs_bot - vs_top), Color(cyan_col.r, cyan_col.g, cyan_col.b, 0.34), false, 1.0)
		draw_line(Vector2(bar_x - 6.0, vs_mid), Vector2(bar_x + bar_w + 6.0, vs_mid), Color(0.84, 0.98, 1.0, 0.72), 1.3)

		var vs_norm: float = clampf(vs_val / 10.0, -1.0, 1.0)
		var vs_cur_y: float = vs_mid - vs_norm * vs_half
		var vs_bar_top: float = minf(vs_mid, vs_cur_y)
		var vs_bar_h: float = absf(vs_cur_y - vs_mid)
		if vs_bar_h > 1.0:
			draw_rect(Rect2(bar_x + 3.0, vs_bar_top, bar_w - 6.0, vs_bar_h), vs_col, true)
		draw_line(Vector2(bar_x - 4.0, vs_cur_y), Vector2(bar_x + bar_w + 4.0, vs_cur_y), vs_col, 2.0)
		draw_string(font, Vector2(right_x + 6.0, vs_top + 9.0), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.62, 0.88, 1.0))
		draw_string(font, Vector2(right_x + 7.0, vs_bot - 1.0), "-", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, warn_col)

		# Lower box: PITCH / ROLL Level Bars
		var att_box := Rect2(right_x, 162.0, right_w, 114.0)
		draw_rect(att_box, Color(0.005, 0.013, 0.018, 0.94), true)
		draw_rect(att_box, Color(cyan_col.r, cyan_col.g, cyan_col.b, 0.42), false, 1.2)
		draw_string(font, Vector2(right_x, 176.0), "ATTITUDE", HORIZONTAL_ALIGNMENT_CENTER, right_w, 11, Color(0.70, 0.94, 1.0))

		var pitch_ok: bool = absf(pitch_deg) <= 12.0
		var roll_ok: bool = absf(roll_deg) <= 12.0
		var pitch_col: Color = ok_col if pitch_ok else warn_col
		var roll_col: Color = ok_col if roll_ok else warn_col

		# PITCH gauge
		draw_string(font, Vector2(right_x + 6.0, 193.0), "P %+03d" % int(roundf(pitch_deg)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, pitch_col)
		_draw_level_bar(Rect2(right_x + 6.0, 198.0, right_w - 12.0, 14.0), pitch_deg / 30.0, pitch_col)

		# ROLL gauge
		draw_string(font, Vector2(right_x + 6.0, 229.0), "R %+03d" % int(roundf(roll_deg)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, roll_col)
		_draw_level_bar(Rect2(right_x + 6.0, 234.0, right_w - 12.0, 14.0), roll_deg / 30.0, roll_col)

		var lvl_ok: bool = pitch_ok and roll_ok
		var lvl_col: Color = ok_col if lvl_ok else warn_col
		var lvl_txt: String = "LEVEL OK" if lvl_ok else "LEVEL SHIP"
		draw_rect(Rect2(right_x + 6.0, 254.0, right_w - 12.0, 16.0), Color(lvl_col.r, lvl_col.g, lvl_col.b, 0.16), true)
		draw_rect(Rect2(right_x + 6.0, 254.0, right_w - 12.0, 16.0), Color(lvl_col.r, lvl_col.g, lvl_col.b, 0.78), false, 1.1)
		draw_string(font, Vector2(right_x + 6.0, 266.0), lvl_txt, HORIZONTAL_ALIGNMENT_CENTER, right_w - 12.0, 10, lvl_col)

		# ----------------------------------------------------------------------
		# BOTTOM LANDING GUIDANCE STATUS BAR
		# ----------------------------------------------------------------------
		var bot_rect := Rect2(10.0, size.y - 36.0, size.x - 20.0, 26.0)
		var bot_txt: String
		var bot_col: Color
		if is_landed:
			bot_txt = "MAG-LOCK ENGAGED — [E] EXIT ELEVATOR HATCH  |  [G] LIFTOFF"
			bot_col = ok_col
		elif aligned_visual:
			bot_txt = "PAD ALIGNED — DESCEND WITH [SHIFT]"
			bot_col = ok_col
		elif in_hangar:
			bot_txt = "IN HANGAR BAY — CENTER SHIP OVER PAD 01"
			bot_col = warn_col
		else:
			bot_txt = "ENTER MAGCON SHIELD — ALIGN OVER PAD 01"
			bot_col = cyan_col

		var bot_pulse: float = (0.76 + 0.24 * sin(elapsed * 6.5)) if is_landed else 0.90
		draw_rect(bot_rect, Color(bot_col.r, bot_col.g, bot_col.b, 0.16 * bot_pulse), true)
		draw_rect(bot_rect, Color(bot_col.r, bot_col.g, bot_col.b, 0.78), false, 1.3)
		var bot_font_sz: int = 12 if is_landed else 13
		draw_string(font, Vector2(bot_rect.position.x, size.y - 18.0), bot_txt, HORIZONTAL_ALIGNMENT_CENTER, bot_rect.size.x, bot_font_sz, bot_col)

		if hit_flash > 0.05:
			draw_rect(Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0), Color(1.0, 0.16, 0.12, hit_flash * 0.72), false, 4.0)

	func _draw_landing_tie_icon(pos: Vector2, col: Color) -> void:
		var fill_c := Color(col.r, col.g, col.b, 0.34)
		# Forward-swept port & starboard wings (convex quads)
		var port_w := PackedVector2Array([
			pos + Vector2(-7.0, 2.0),
			pos + Vector2(-21.0, -14.0),
			pos + Vector2(-17.0, 12.0),
			pos + Vector2(-6.0, 10.0),
		])
		var stbd_w := PackedVector2Array([
			pos + Vector2(7.0, 2.0),
			pos + Vector2(6.0, 10.0),
			pos + Vector2(17.0, 12.0),
			pos + Vector2(21.0, -14.0),
		])
		# Dorsal top wing spine (convex diamond)
		var top_w := PackedVector2Array([
			pos + Vector2(0.0, -20.0),
			pos + Vector2(3.2, -5.0),
			pos + Vector2(0.0, 13.0),
			pos + Vector2(-3.2, -5.0),
		])
		for poly in [port_w, stbd_w, top_w]:
			draw_colored_polygon(poly, fill_c)
			var out := PackedVector2Array(poly)
			out.append(poly[0])
			draw_polyline(out, col, 1.6, true)

		# Central octagonal cockpit pod
		var pod := PackedVector2Array()
		for i in range(8):
			var a: float = (float(i) / 8.0) * TAU + PI / 8.0
			pod.append(pos + Vector2(cos(a) * 6.8, sin(a) * 6.8))
		draw_colored_polygon(pod, Color(col.r, col.g, col.b, 0.62))
		var pod_out := PackedVector2Array(pod)
		pod_out.append(pod[0])
		draw_polyline(pod_out, Color(0.95, 1.0, 0.98, 0.98), 1.5, true)
		draw_circle(pos, 2.2, Color(0.95, 1.0, 0.98))

	func _draw_level_bar(rect: Rect2, norm_val: float, col: Color) -> void:
		draw_rect(rect, Color(0.015, 0.030, 0.042, 0.95), true)
		draw_rect(rect, Color(col.r, col.g, col.b, 0.42), false, 1.0)
		var cx: float = rect.position.x + rect.size.x * 0.5
		var half_w: float = rect.size.x * 0.5 - 3.0
		# Safe center zone band
		var safe_half: float = half_w * (12.0 / 30.0)
		draw_rect(Rect2(cx - safe_half, rect.position.y + 2.0, safe_half * 2.0, rect.size.y - 4.0), Color(0.20, 0.92, 0.48, 0.16), true)
		# Center zero reference tick
		draw_line(Vector2(cx, rect.position.y - 1.0), Vector2(cx, rect.end.y + 1.0), Color(0.84, 0.98, 1.0, 0.75), 1.2)
		# Moving value indicator
		var n: float = clampf(norm_val, -1.0, 1.0)
		var px: float = cx + n * half_w
		var bar_left: float = minf(cx, px)
		var bar_w: float = absf(px - cx)
		if bar_w > 1.0:
			draw_rect(Rect2(bar_left, rect.position.y + 3.0, bar_w, rect.size.y - 6.0), Color(col.r, col.g, col.b, 0.65), true)
		draw_line(Vector2(px, rect.position.y + 1.0), Vector2(px, rect.end.y - 1.0), col, 2.4)

	func _project_rel(rel: Vector3, max_range: float) -> Dictionary:
		var nx: float = rel.x / max_range
		var nz: float = rel.z / max_range
		var planar := Vector2(nx, nz)
		var dist_n: float = planar.length()
		var clamped: bool = dist_n > 0.96
		if clamped and dist_n > 0.0001:
			planar = planar / dist_n * 0.96
		var base_pt := CENTER + Vector2(planar.x * RX, planar.y * RY)
		var elev: float = clampf(rel.y / max_range, -0.62, 0.62) * 68.0
		var blip_pt := Vector2(
			clampf(base_pt.x, 22.0, size.x - 22.0),
			clampf(base_pt.y - elev, 44.0, size.y - 44.0)
		)
		return {
			"base": base_pt,
			"blip": blip_pt,
			"clamped": clamped,
		}

	func _kind_color(kind: int) -> Color:
		match kind:
			GameConfig.TargetKind.FIGHTER:
				return Color(1.0, 0.26, 0.24)
			GameConfig.TargetKind.TURRET:
				return Color(1.0, 0.48, 0.18)
			GameConfig.TargetKind.RING:
				return Color(0.30, 1.0, 0.66)
			_:
				return Color(1.0, 0.76, 0.22)

	func _draw_target_icon(pos: Vector2, kind: int, col: Color) -> void:
		match kind:
			GameConfig.TargetKind.FIGHTER:
				var pts := PackedVector2Array([
					pos + Vector2(0.0, -7.0),
					pos + Vector2(6.2, 0.0),
					pos + Vector2(0.0, 7.0),
					pos + Vector2(-6.2, 0.0),
				])
				draw_colored_polygon(pts, col)
				var out := PackedVector2Array(pts)
				out.append(pts[0])
				draw_polyline(out, Color(1.0, 0.85, 0.85, 0.85), 1.1, true)
			GameConfig.TargetKind.TURRET:
				draw_rect(Rect2(pos - Vector2(5.2, 5.2), Vector2(10.4, 10.4)), col, true)
				draw_rect(Rect2(pos - Vector2(5.2, 5.2), Vector2(10.4, 10.4)), Color(1.0, 0.9, 0.75, 0.8), false, 1.0)
			GameConfig.TargetKind.RING:
				draw_arc(pos, 7.0, 0.0, TAU, 24, col, 2.2, true)
			_:
				draw_circle(pos, 4.8, col)
				draw_arc(pos, 6.8, 0.0, TAU, 16, Color(col.r, col.g, col.b, 0.6), 1.0, true)

	func _draw_lock_diamond(pos: Vector2, r: float, col: Color) -> void:
		var pts := PackedVector2Array([
			pos + Vector2(0.0, -r),
			pos + Vector2(r, 0.0),
			pos + Vector2(0.0, r),
			pos + Vector2(-r, 0.0),
			pos + Vector2(0.0, -r),
		])
		draw_polyline(pts, col, 2.0, true)
		var cr: float = r + 3.5
		draw_line(pos + Vector2(0.0, -cr), pos + Vector2(0.0, -r + 2.0), col, 1.5, true)
		draw_line(pos + Vector2(0.0, cr), pos + Vector2(0.0, r - 2.0), col, 1.5, true)
		draw_line(pos + Vector2(-cr, 0.0), pos + Vector2(-r + 2.0, 0.0), col, 1.5, true)
		draw_line(pos + Vector2(cr, 0.0), pos + Vector2(r - 2.0, 0.0), col, 1.5, true)

	func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color, width: float) -> void:
		var pts := PackedVector2Array()
		var segs: int = 64
		for i in range(segs + 1):
			var a: float = (float(i) / float(segs)) * TAU
			pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
		draw_polyline(pts, col, width, true)

	func _draw_corner_brackets(rect: Rect2, len_px: float, col: Color) -> void:
		var x0: float = rect.position.x
		var y0: float = rect.position.y
		var x1: float = rect.end.x
		var y1: float = rect.end.y
		draw_line(Vector2(x0, y0), Vector2(x0 + len_px, y0), col, 2.2)
		draw_line(Vector2(x0, y0), Vector2(x0, y0 + len_px), col, 2.2)
		draw_line(Vector2(x1, y0), Vector2(x1 - len_px, y0), col, 2.2)
		draw_line(Vector2(x1, y0), Vector2(x1, y0 + len_px), col, 2.2)
		draw_line(Vector2(x0, y1), Vector2(x0 + len_px, y1), col, 2.2)
		draw_line(Vector2(x0, y1), Vector2(x0, y1 - len_px), col, 2.2)
		draw_line(Vector2(x1, y1), Vector2(x1 - len_px, y1), col, 2.2)
		draw_line(Vector2(x1, y1), Vector2(x1, y1 - len_px), col, 2.2)


# ==============================================================================
# 2. LEFT SCREEN (512x320): ARMAMENT & PROPULSION MFD
# ==============================================================================
class ArmamentScreenControl extends Control:
	var elapsed: float = 0.0
	var cloak_amount: float = 0.0
	var weapon_energy: float = 1.0
	var fire_mode: int = 0
	var speed: float = 0.0
	var throttle: float = 0.5
	var is_boosting: bool = false
	var boost_energy: float = 1.0
	var hit_flash: float = 0.0
	var cannon_heat: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	var _alt_fallback_idx: int = 0

	func step_cannon_heat(delta: float, fired_cannons: Array, fire_flash: float, mode: int) -> void:
		for i in range(5):
			cannon_heat[i] = maxf(cannon_heat[i] - delta * 4.5, 0.0)

		var lit_any: bool = false
		if fired_cannons.size() == 5 and (fired_cannons[0] is bool or fired_cannons[0] is float):
			for i in range(5):
				var v: Variant = fired_cannons[i]
				if v is bool and (v as bool):
					cannon_heat[i] = 1.0
					lit_any = true
				elif v is float and float(v) > 0.05:
					cannon_heat[i] = maxf(cannon_heat[i], clampf(float(v), 0.0, 1.0))
					lit_any = true
		else:
			for entry in fired_cannons:
				if entry is int or entry is float:
					var idx: int = int(entry)
					if idx >= 0 and idx < 5:
						cannon_heat[idx] = 1.0
						lit_any = true

		if not lit_any and fire_flash > 0.65:
			match mode:
				GameConfig.FireMode.SALVO:
					for i in range(5):
						cannon_heat[i] = maxf(cannon_heat[i], fire_flash)
				GameConfig.FireMode.LINKED:
					for i in range(3):
						cannon_heat[i] = maxf(cannon_heat[i], fire_flash)
				_:
					cannon_heat[_alt_fallback_idx] = maxf(cannon_heat[_alt_fallback_idx], fire_flash)
					_alt_fallback_idx = (_alt_fallback_idx + 1) % 5

	func _draw() -> void:
		var font: Font = ThemeDB.fallback_font
		var c: float = clampf(cloak_amount, 0.0, 1.0)

		var bg_col: Color = Color(0.014, 0.020, 0.018).lerp(Color(0.007, 0.020, 0.030), c)
		var frame_col: Color = Color(0.94, 0.44, 0.18).lerp(Color(0.18, 0.88, 1.0), c)
		var label_col: Color = Color(0.96, 0.78, 0.56).lerp(Color(0.72, 0.96, 1.0), c)
		var micro_col := Color(frame_col.r, frame_col.g, frame_col.b, 0.55)

		draw_rect(Rect2(Vector2.ZERO, size), bg_col, true)
		for y_px in range(0, int(size.y), 3):
			draw_line(Vector2(0.0, float(y_px)), Vector2(size.x, float(y_px)), Color(0.0, 0.0, 0.0, 0.18), 1.0)

		draw_rect(Rect2(4.0, 4.0, size.x - 8.0, size.y - 8.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.44), false, 1.5)
		_draw_corner_brackets(Rect2(7.0, 7.0, size.x - 14.0, size.y - 14.0), 15.0, frame_col)

		# Header bar
		draw_rect(Rect2(10.0, 10.0, size.x - 20.0, 26.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.15), true)
		draw_line(Vector2(10.0, 36.0), Vector2(size.x - 10.0, 36.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.40), 1.2)
		draw_string(font, Vector2(18.0, 28.0), "ARMAMENT // PROPULSION", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, label_col)

		var mode_tag: String = "[F] " + _short_fire_mode(fire_mode)
		var badge_rect := Rect2(348.0, 13.0, 146.0, 20.0)
		draw_rect(badge_rect, Color(0.16, 0.92, 0.42, 0.18), true)
		draw_rect(badge_rect, Color(0.24, 1.0, 0.48, 0.88), false, 1.3)
		draw_string(font, Vector2(badge_rect.position.x, 27.5), mode_tag, HORIZONTAL_ALIGNMENT_CENTER, badge_rect.size.x, 12, Color(0.46, 1.0, 0.64))

		# Vertical divider between 5-cannon schematic & propulsion telemetry
		draw_line(Vector2(262.0, 42.0), Vector2(262.0, 276.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.34), 1.3)

		# Left panel: Tri-Wing TIE/ph Phantom 5-Cannon Schematic
		draw_string(font, Vector2(16.0, 54.0), "L-S9.3 // 5X CANNON", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)
		_draw_cannon_schematic(font, frame_col, label_col)

		# Right panel: Giant Digital SPEED, THROTTLE (50% OPT), ION BOOST, LASER CAPACITOR
		var rx: float = 274.0
		var rw: float = 222.0

		# Giant Clear Digital Speed Readout
		draw_string(font, Vector2(rx, 55.0), "VELOCITY", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, label_col)
		draw_string(font, Vector2(rx + rw - 62.0, 55.0), "MGLT %02d" % int(clampf(absf(speed) * 0.42, 0.0, 99.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, micro_col)
		var spd_box := Rect2(rx, 60.0, rw, 48.0)
		var spd_col: Color = Color(1.0, 0.38, 0.14) if is_boosting else Color(0.98, 0.92, 0.76).lerp(Color(0.68, 0.98, 1.0), c)
		draw_rect(spd_box, Color(spd_col.r, spd_col.g, spd_col.b, 0.11), true)
		draw_rect(spd_box, Color(spd_col.r, spd_col.g, spd_col.b, 0.56), false, 1.5)
		draw_string(font, Vector2(rx + 12.0, 94.0), "%03d M/S" % int(roundf(absf(speed))), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, spd_col)
		if is_boosting:
			draw_rect(Rect2(rx + 158.0, 72.0, 54.0, 24.0), Color(1.0, 0.24, 0.10, 0.32), true)
			draw_rect(Rect2(rx + 158.0, 72.0, 54.0, 24.0), Color(1.0, 0.38, 0.16, 0.95), false, 1.3)
			draw_string(font, Vector2(rx + 158.0, 89.0), "BST", HORIZONTAL_ALIGNMENT_CENTER, 54.0, 14, Color(1.0, 0.52, 0.26))

		# Throttle bar WITH distinct 50% OPT agility sweet-spot marker
		var in_sweet_spot: bool = (not is_boosting) and absf(throttle - 0.5) < 0.08
		draw_string(font, Vector2(rx, 128.0), "THROTTLE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, label_col)
		var thr_txt: String = "MAX+" if is_boosting else "%3d%%" % int(roundf(throttle * 100.0))
		var thr_col: Color = Color(1.0, 0.30, 0.12) if is_boosting else (Color(1.0, 0.90, 0.46) if in_sweet_spot else Color(1.0, 0.68, 0.20))
		draw_string(font, Vector2(rx + rw - 44.0, 128.0), thr_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, thr_col)
		var thr_rect := Rect2(rx, 136.0, rw, 21.0)
		_draw_segmented_bar(thr_rect, 1.0 if is_boosting else throttle, 16, thr_col)

		var sweet_x: float = thr_rect.position.x + thr_rect.size.x * 0.5
		var sweet_col: Color = Color(1.0, 0.96, 0.72, 1.0) if in_sweet_spot else Color(0.95, 0.86, 0.52, 0.84)
		draw_line(Vector2(sweet_x, thr_rect.position.y - 4.0), Vector2(sweet_x, thr_rect.end.y + 4.0), sweet_col, 2.2)
		var top_chev := PackedVector2Array([
			Vector2(sweet_x - 5.0, thr_rect.position.y - 7.0),
			Vector2(sweet_x + 5.0, thr_rect.position.y - 7.0),
			Vector2(sweet_x, thr_rect.position.y - 1.5),
		])
		var bot_chev := PackedVector2Array([
			Vector2(sweet_x - 5.0, thr_rect.end.y + 7.0),
			Vector2(sweet_x + 5.0, thr_rect.end.y + 7.0),
			Vector2(sweet_x, thr_rect.end.y + 1.5),
		])
		draw_colored_polygon(top_chev, sweet_col)
		draw_colored_polygon(bot_chev, sweet_col)
		draw_string(font, Vector2(sweet_x + 8.0, 128.0), "50% OPT", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sweet_col)

		# Ion Boost Capacitor bar
		draw_string(font, Vector2(rx, 183.0), "ION BOOST", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, label_col)
		draw_string(font, Vector2(rx + rw - 44.0, 183.0), "%3d%%" % int(roundf(boost_energy * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.74, 0.28))
		var bst_col: Color = Color(1.0, 0.42, 0.14) if is_boosting else Color(0.98, 0.72, 0.22)
		_draw_segmented_bar(Rect2(rx, 189.0, rw, 21.0), boost_energy, 16, bst_col)

		# Laser Capacitor bar
		draw_string(font, Vector2(rx, 234.0), "LASER CAPACITOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, label_col)
		var cap_col: Color = Color(0.24, 1.0, 0.46) if weapon_energy > 0.25 else Color(1.0, 0.28, 0.18)
		draw_string(font, Vector2(rx + rw - 44.0, 234.0), "%3d%%" % int(roundf(weapon_energy * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, cap_col)
		_draw_segmented_bar(Rect2(rx, 240.0, rw, 21.0), weapon_energy, 16, cap_col)

		# Bottom fire mode selector strip
		var modes: Array[String] = ["[F] ALT", "TRI-WING", "5-SALVO"]
		var tab_w: float = 158.0
		for i in range(3):
			var tab_rect := Rect2(14.0 + float(i) * (tab_w + 5.0), 283.0, tab_w, 24.0)
			var selected: bool = (fire_mode == i)
			var tab_col: Color = Color(0.26, 1.0, 0.50) if selected else Color(frame_col.r, frame_col.g, frame_col.b, 0.42)
			if selected:
				draw_rect(tab_rect, Color(0.18, 0.92, 0.44, 0.22), true)
				draw_rect(Rect2(tab_rect.position.x, tab_rect.position.y, tab_rect.size.x, 3.0), tab_col, true)
			draw_rect(tab_rect, tab_col, false, 1.3)
			draw_string(font, Vector2(tab_rect.position.x, tab_rect.position.y + 17.0), modes[i], HORIZONTAL_ALIGNMENT_CENTER, tab_rect.size.x, 13, tab_col)

		if hit_flash > 0.05:
			draw_rect(Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0), Color(1.0, 0.16, 0.12, hit_flash * 0.70), false, 4.0)

	func _draw_cannon_schematic(font: Font, frame_col: Color, label_col: Color) -> void:
		var sc := Vector2(135.0, 166.0)
		var wire_col := Color(frame_col.r, frame_col.g, frame_col.b, 0.66)
		var rib_col := Color(frame_col.r, frame_col.g, frame_col.b, 0.30)
		var fill_col := Color(frame_col.r, frame_col.g, frame_col.b, 0.12)

		draw_line(sc - Vector2(102.0, 0.0), sc + Vector2(102.0, 0.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.14), 1.0)
		draw_line(sc - Vector2(0.0, 94.0), sc + Vector2(0.0, 94.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.14), 1.0)

		var top_wing := PackedVector2Array([
			sc + Vector2(-14.0, -22.0),
			sc + Vector2(-8.0, -76.0),
			sc + Vector2(0.0, -90.0),
			sc + Vector2(8.0, -76.0),
			sc + Vector2(14.0, -22.0),
		])
		var port_wing := PackedVector2Array([
			sc + Vector2(-22.0, 4.0),
			sc + Vector2(-78.0, 42.0),
			sc + Vector2(-90.0, 54.0),
			sc + Vector2(-68.0, 56.0),
			sc + Vector2(-10.0, 26.0),
		])
		var stbd_wing := PackedVector2Array([
			sc + Vector2(22.0, 4.0),
			sc + Vector2(78.0, 42.0),
			sc + Vector2(90.0, 54.0),
			sc + Vector2(68.0, 56.0),
			sc + Vector2(10.0, 26.0),
		])

		for wing in [top_wing, port_wing, stbd_wing]:
			draw_colored_polygon(wing, fill_col)
			var outline := PackedVector2Array(wing)
			outline.append(wing[0])
			draw_polyline(outline, wire_col, 1.6, true)

		draw_line(sc + Vector2(0.0, -24.0), sc + Vector2(0.0, -86.0), rib_col, 1.1, true)
		draw_line(sc + Vector2(-16.0, 14.0), sc + Vector2(-84.0, 50.0), rib_col, 1.1, true)
		draw_line(sc + Vector2(16.0, 14.0), sc + Vector2(84.0, 50.0), rib_col, 1.1, true)

		var pod_out := PackedVector2Array()
		var pod_in := PackedVector2Array()
		for i in range(8):
			var a: float = (float(i) / 8.0) * TAU + PI / 8.0
			pod_out.append(sc + Vector2(cos(a) * 26.0, sin(a) * 26.0))
			pod_in.append(sc + Vector2(cos(a) * 12.0, sin(a) * 12.0))
		draw_colored_polygon(pod_out, Color(frame_col.r, frame_col.g, frame_col.b, 0.22))
		pod_out.append(pod_out[0])
		pod_in.append(pod_in[0])
		draw_polyline(pod_out, label_col, 1.7, true)
		draw_polyline(pod_in, wire_col, 1.2, true)
		draw_line(sc + Vector2(-14.0, 22.0), sc + Vector2(-28.0, 40.0), wire_col, 1.4, true)
		draw_line(sc + Vector2(14.0, 22.0), sc + Vector2(28.0, 40.0), wire_col, 1.4, true)

		var cannon_pts: Array[Vector2] = [
			sc + Vector2(0.0, -90.0),    # 0: TOP
			sc + Vector2(-90.0, 54.0),   # 1: PORT
			sc + Vector2(90.0, 54.0),    # 2: STBD
			sc + Vector2(-28.0, 42.0),   # 3: CHIN-L
			sc + Vector2(28.0, 42.0),    # 4: CHIN-R
		]
		var label_offsets: Array[Vector2] = [
			Vector2(14.0, 4.0),
			Vector2(-24.0, 22.0),
			Vector2(-18.0, 22.0),
			Vector2(-34.0, 38.0),
			Vector2(-10.0, 38.0),
		]

		for i in range(5):
			var p: Vector2 = cannon_pts[i]
			var h: float = cannon_heat[i]
			var armed_in_mode: bool = (fire_mode != GameConfig.FireMode.LINKED) or (i < 3)
			var idle_col: Color = Color(0.28, 0.72, 0.44, 0.92) if armed_in_mode else Color(0.36, 0.42, 0.40, 0.48)
			var hot_col := Color(0.30, 1.0, 0.48, 1.0)
			var col: Color = idle_col.lerp(hot_col, h)

			if h > 0.05:
				draw_circle(p, 11.0 + h * 7.5, Color(0.22, 1.0, 0.44, h * 0.30))
				draw_line(p, p + Vector2(0.0, -14.0 - h * 14.0), Color(0.62, 1.0, 0.72, h * 0.92), 2.4, true)

			draw_circle(p, 5.2 + h * 2.0, col)
			draw_arc(p, 8.8, 0.0, TAU, 20, col, 1.4, true)
			var lbl: String = GameConfig.CANNON_LABELS[i]
			draw_string(font, p + label_offsets[i], lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, label_col.lerp(Color(0.58, 1.0, 0.72), h))

	func _draw_segmented_bar(rect: Rect2, frac: float, segs: int, fill_col: Color) -> void:
		draw_rect(rect, Color(0.03, 0.05, 0.05, 0.92), true)
		draw_rect(rect, Color(fill_col.r, fill_col.g, fill_col.b, 0.44), false, 1.2)
		var gap: float = 2.5
		var inner_w: float = rect.size.x - 6.0
		var seg_w: float = (inner_w - gap * float(segs - 1)) / float(segs)
		var active_segs: int = int(roundf(clampf(frac, 0.0, 1.0) * float(segs)))
		for i in range(segs):
			var sx: float = rect.position.x + 3.0 + float(i) * (seg_w + gap)
			var s_rect := Rect2(sx, rect.position.y + 3.0, seg_w, rect.size.y - 6.0)
			if i < active_segs:
				draw_rect(s_rect, fill_col, true)
			else:
				draw_rect(s_rect, Color(fill_col.r, fill_col.g, fill_col.b, 0.14), true)

	func _short_fire_mode(mode: int) -> String:
		match mode:
			GameConfig.FireMode.LINKED:
				return "TRI-WING"
			GameConfig.FireMode.SALVO:
				return "5-SALVO"
			_:
				return "ALT"

	func _draw_corner_brackets(rect: Rect2, len_px: float, col: Color) -> void:
		var x0: float = rect.position.x
		var y0: float = rect.position.y
		var x1: float = rect.end.x
		var y1: float = rect.end.y
		draw_line(Vector2(x0, y0), Vector2(x0 + len_px, y0), col, 2.2)
		draw_line(Vector2(x0, y0), Vector2(x0, y0 + len_px), col, 2.2)
		draw_line(Vector2(x1, y0), Vector2(x1 - len_px, y0), col, 2.2)
		draw_line(Vector2(x1, y0), Vector2(x1, y0 + len_px), col, 2.2)
		draw_line(Vector2(x0, y1), Vector2(x0 + len_px, y1), col, 2.2)
		draw_line(Vector2(x0, y1), Vector2(x0, y1 - len_px), col, 2.2)
		draw_line(Vector2(x1, y1), Vector2(x1 - len_px, y1), col, 2.2)
		draw_line(Vector2(x1, y1), Vector2(x1, y1 - len_px), col, 2.2)


# ==============================================================================
# 3. RIGHT SCREEN (512x320): STYGIUM // SYSTEMS DIAGNOSTICS MFD
# ==============================================================================
class CloakDiagScreenControl extends Control:
	var elapsed: float = 0.0
	var cloak_active: bool = false
	var cloak_amount: float = 0.0
	var cloak_energy: float = 1.0
	var ambush_window: float = 0.0
	var hull: float = 1.0
	var shields: float = 1.0
	var gear_deployed: bool = false
	var gear_amount: float = 0.0
	var is_landed: bool = false
	var has_station: bool = false
	var station_distance: float = -1.0
	var hit_flash: float = 0.0

	func _draw() -> void:
		var font: Font = ThemeDB.fallback_font
		var c: float = clampf(cloak_amount, 0.0, 1.0)
		var engaged: bool = cloak_active or c > 0.15

		var bg_col: Color = Color(0.009, 0.016, 0.026).lerp(Color(0.007, 0.028, 0.046), c)
		var cyan_main: Color = Color(0.22, 0.80, 1.0).lerp(Color(0.28, 0.98, 1.0), c)
		var violet_harm := Color(0.56, 0.36, 1.0)
		var frame_col: Color = Color(0.22, 0.72, 0.96, 0.60).lerp(Color(0.28, 0.98, 1.0, 0.92), c)

		draw_rect(Rect2(Vector2.ZERO, size), bg_col, true)
		for y_px in range(0, int(size.y), 3):
			draw_line(Vector2(0.0, float(y_px)), Vector2(size.x, float(y_px)), Color(0.0, 0.0, 0.0, 0.18), 1.0)

		draw_rect(Rect2(4.0, 4.0, size.x - 8.0, size.y - 8.0), frame_col, false, 1.5)
		_draw_corner_brackets(Rect2(7.0, 7.0, size.x - 14.0, size.y - 14.0), 15.0, cyan_main)

		# Header bar
		draw_rect(Rect2(10.0, 10.0, size.x - 20.0, 26.0), Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.14), true)
		draw_line(Vector2(10.0, 36.0), Vector2(size.x - 10.0, 36.0), Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.42), 1.2)
		draw_string(font, Vector2(18.0, 28.0), "STYGIUM // SYSTEMS", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.78, 0.96, 1.0))

		# Cloak status badge (READY / CLOAKED / AMBUSH / CHARGING)
		var status_txt: String
		var status_col: Color
		if engaged:
			status_txt = "CLOAKED"
			status_col = Color(0.28, 1.0, 1.0)
		elif ambush_window > 0.05:
			status_txt = "AMBUSH %.1fS" % ambush_window
			status_col = Color(1.0, 0.88, 0.34)
		elif cloak_energy >= 0.25:
			status_txt = "READY"
			status_col = Color(0.42, 0.92, 1.0)
		else:
			status_txt = "CHARGING"
			status_col = Color(1.0, 0.66, 0.20)

		var badge := Rect2(344.0, 13.0, 150.0, 20.0)
		var badge_pulse: float = (0.72 + 0.28 * sin(elapsed * 8.0)) if (engaged or ambush_window > 0.05) else 0.88
		draw_rect(badge, Color(status_col.r, status_col.g, status_col.b, 0.18 * badge_pulse), true)
		draw_rect(badge, Color(status_col.r, status_col.g, status_col.b, 0.88), false, 1.3)
		draw_string(font, Vector2(badge.position.x, 27.5), status_txt, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 13, status_col)

		# --- Dual-Harmonic Stygium Crystal Analyzer Scope (clean vertical draw_line ticks) ---
		var wave_rect := Rect2(16.0, 44.0, 404.0, 94.0)
		draw_rect(wave_rect, Color(0.005, 0.012, 0.022, 0.94), true)
		draw_rect(wave_rect, Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.46), false, 1.3)

		var mid_y: float = wave_rect.position.y + wave_rect.size.y * 0.5
		draw_line(Vector2(wave_rect.position.x, mid_y), Vector2(wave_rect.end.x, mid_y), Color(0.18, 0.64, 0.82, 0.24), 1.0)
		draw_line(Vector2(wave_rect.position.x, mid_y - 23.0), Vector2(wave_rect.end.x, mid_y - 23.0), Color(0.18, 0.64, 0.82, 0.12), 1.0)
		draw_line(Vector2(wave_rect.position.x, mid_y + 23.0), Vector2(wave_rect.end.x, mid_y + 23.0), Color(0.18, 0.64, 0.82, 0.12), 1.0)
		for gx in range(1, 8):
			var vx: float = wave_rect.position.x + wave_rect.size.x * (float(gx) / 8.0)
			draw_line(Vector2(vx, wave_rect.position.y), Vector2(vx, wave_rect.end.y), Color(0.18, 0.64, 0.82, 0.16), 1.0)

		var samples: int = 84
		var pts_primary := PackedVector2Array()
		var pts_harmonic := PackedVector2Array()
		var speed_mult: float = lerpf(2.8, 10.8, c)
		var amp_scale: float = lerpf(13.0, 33.0, c) * (0.35 + 0.65 * cloak_energy)
		var freq: float = lerpf(0.036, 0.068, c)
		var fill_col := Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.14 + c * 0.10)

		for i in range(samples + 1):
			var t: float = float(i) / float(samples)
			var px: float = wave_rect.position.x + 4.0 + t * (wave_rect.size.x - 8.0)
			var env: float = sin(t * PI)
			var y1: float = (
				sin(px * freq + elapsed * speed_mult) * 0.66
				+ sin(px * freq * 2.35 - elapsed * speed_mult * 1.45) * 0.34
			) * amp_scale * env
			var y2: float = (
				cos(px * freq * 1.55 - elapsed * speed_mult * 0.90) * 0.58
				+ sin(px * freq * 3.15 + elapsed * speed_mult * 1.85) * 0.28
			) * amp_scale * 0.72 * env
			pts_primary.append(Vector2(px, mid_y + y1))
			pts_harmonic.append(Vector2(px, mid_y + y2))
			if i % 2 == 0 and absf(y1) > 1.0:
				draw_line(Vector2(px, mid_y), Vector2(px, mid_y + y1), fill_col, 2.0)

		draw_polyline(pts_harmonic, Color(violet_harm.r, violet_harm.g, violet_harm.b, 0.62 + c * 0.28), 1.8, true)
		draw_polyline(pts_primary, Color(0.22, 0.94, 1.0, 0.42 + c * 0.32), 4.4, true)
		draw_polyline(pts_primary, Color(0.80, 1.0, 1.0, 0.96), 1.8, true)

		var freq_val: float = lerpf(1.42, 4.86, c) + sin(elapsed * 3.0) * 0.04
		var coh_pct: int = int(roundf(lerpf(74.0, 99.0, c) * (0.5 + 0.5 * cloak_energy)))
		draw_string(font, Vector2(24.0, 60.0), "STYG %.2f THz" % freq_val, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.62, 0.94, 1.0, 0.90))
		draw_string(font, Vector2(24.0, 130.0), "COH %02d%% // DUAL-HARM" % coh_pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.56, 0.80, 1.0, 0.78))
		if engaged:
			draw_string(font, Vector2(314.0, 60.0), "PHASE LOCK", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.42, 1.0, 1.0))

		# Mini Stygium Crystal Resonance Box
		var crys_box := Rect2(428.0, 44.0, 68.0, 94.0)
		draw_rect(crys_box, Color(0.006, 0.015, 0.026, 0.92), true)
		draw_rect(crys_box, Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.44), false, 1.2)
		var cc := crys_box.position + Vector2(34.0, 45.0)
		var ring_r: float = 20.0 + sin(elapsed * lerpf(3.0, 11.0, c)) * 2.5
		draw_arc(cc, ring_r, 0.0, TAU, 24, Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.45 + c * 0.40), 1.4, true)
		var c_poly := PackedVector2Array([
			cc + Vector2(0.0, -21.0),
			cc + Vector2(11.0, -6.0),
			cc + Vector2(11.0, 6.0),
			cc + Vector2(0.0, 21.0),
			cc + Vector2(-11.0, 6.0),
			cc + Vector2(-11.0, -6.0),
		])
		draw_colored_polygon(c_poly, Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.24 + c * 0.40))
		var c_out := PackedVector2Array(c_poly)
		c_out.append(c_poly[0])
		draw_polyline(c_out, Color(0.76, 1.0, 1.0, 0.92), 1.5, true)
		draw_string(font, Vector2(438.0, 131.0), "CORE 09", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.60, 0.90, 1.0, 0.85))

		# --- Diagnostic Bars (Cloak Charge, Deflector Shields, Hull Integrity) ---
		draw_string(font, Vector2(18.0, 159.0), "STYGIUM CLOAK CHARGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.76, 0.95, 1.0))
		draw_string(font, Vector2(446.0, 159.0), "%3d%%" % int(roundf(cloak_energy * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, cyan_main)
		_draw_bar(Rect2(16.0, 165.0, 480.0, 20.0), cloak_energy, 24, cyan_main)

		draw_string(font, Vector2(18.0, 205.0), "DEFLECTOR SHIELDS", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.68, 0.88, 1.0))
		var sh_col := Color(0.30, 0.76, 1.0)
		draw_string(font, Vector2(446.0, 205.0), "%3d%%" % int(roundf(shields * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, sh_col)
		_draw_bar(Rect2(16.0, 211.0, 480.0, 19.0), shields, 24, sh_col)

		draw_string(font, Vector2(18.0, 250.0), "DURASTEEL HULL INTEGRITY", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.84, 0.94, 0.88))
		var hull_col: Color = Color(0.28, 0.96, 0.52)
		if hull < 0.30:
			hull_col = Color(1.0, 0.24, 0.18)
		elif hull < 0.60:
			hull_col = Color(1.0, 0.74, 0.20)
		draw_string(font, Vector2(446.0, 250.0), "%3d%%" % int(roundf(hull * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, hull_col)
		_draw_bar(Rect2(16.0, 256.0, 480.0, 19.0), hull, 24, hull_col)

		# Bottom footer: GEAR Status, System Health & Station Distance (STN XXXM)
		draw_rect(Rect2(10.0, 285.0, size.x - 20.0, 25.0), Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.12), true)
		draw_line(Vector2(10.0, 285.0), Vector2(size.x - 10.0, 285.0), Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.38), 1.2)

		var gear_txt: String
		var gear_col: Color
		if is_landed:
			gear_txt = "GEAR: LOCKED"
			gear_col = Color(0.26, 1.0, 0.52)
		elif gear_deployed and gear_amount >= 0.95:
			gear_txt = "GEAR: DOWN"
			gear_col = Color(0.32, 0.98, 0.54)
		elif gear_amount > 0.05 and gear_amount < 0.95:
			gear_txt = "GEAR: TRANS"
			gear_col = Color(1.0, 0.74, 0.22)
		else:
			gear_txt = "GEAR: UP"
			gear_col = Color(0.58, 0.74, 0.86)
		draw_string(font, Vector2(18.0, 302.5), gear_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, gear_col)

		var sys_txt: String = "HULL ALERT" if hull < 0.35 else ("MAG-LOCK" if is_landed else "SYS NOMINAL")
		var sys_col: Color = Color(1.0, 0.28, 0.20) if hull < 0.35 else (Color(0.26, 1.0, 0.52) if is_landed else Color(0.40, 0.94, 0.62))
		draw_string(font, Vector2(180.0, 302.5), sys_txt, HORIZONTAL_ALIGNMENT_CENTER, 152.0, 12, sys_col)

		var stn_txt: String = "STN %dM" % int(roundf(maxf(station_distance, 0.0))) if (has_station and station_distance >= 0.0) else "STN ---M"
		var stn_col: Color = Color(0.46, 0.98, 1.0) if (has_station and station_distance < 220.0) else Color(0.76, 0.94, 1.0)
		draw_string(font, Vector2(346.0, 302.5), stn_txt, HORIZONTAL_ALIGNMENT_RIGHT, 148.0, 14, stn_col)

		if hit_flash > 0.05:
			draw_rect(Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0), Color(1.0, 0.16, 0.12, hit_flash * 0.74), false, 4.0)

	func _draw_bar(rect: Rect2, frac: float, segs: int, fill_col: Color) -> void:
		draw_rect(rect, Color(0.025, 0.045, 0.065, 0.94), true)
		draw_rect(rect, Color(fill_col.r, fill_col.g, fill_col.b, 0.44), false, 1.2)
		var gap: float = 2.5
		var inner_w: float = rect.size.x - 6.0
		var seg_w: float = (inner_w - gap * float(segs - 1)) / float(segs)
		var active_segs: int = int(roundf(clampf(frac, 0.0, 1.0) * float(segs)))
		for i in range(segs):
			var sx: float = rect.position.x + 3.0 + float(i) * (seg_w + gap)
			var s_rect := Rect2(sx, rect.position.y + 3.0, seg_w, rect.size.y - 6.0)
			if i < active_segs:
				draw_rect(s_rect, fill_col, true)
			else:
				draw_rect(s_rect, Color(fill_col.r, fill_col.g, fill_col.b, 0.14), true)

	func _draw_corner_brackets(rect: Rect2, len_px: float, col: Color) -> void:
		var x0: float = rect.position.x
		var y0: float = rect.position.y
		var x1: float = rect.end.x
		var y1: float = rect.end.y
		draw_line(Vector2(x0, y0), Vector2(x0 + len_px, y0), col, 2.2)
		draw_line(Vector2(x0, y0), Vector2(x0, y0 + len_px), col, 2.2)
		draw_line(Vector2(x1, y0), Vector2(x1 - len_px, y0), col, 2.2)
		draw_line(Vector2(x1, y0), Vector2(x1, y0 + len_px), col, 2.2)
		draw_line(Vector2(x0, y1), Vector2(x0 + len_px, y1), col, 2.2)
		draw_line(Vector2(x0, y1), Vector2(x0, y1 - len_px), col, 2.2)
		draw_line(Vector2(x1, y1), Vector2(x1 - len_px, y1), col, 2.2)
		draw_line(Vector2(x1, y1), Vector2(x1, y1 - len_px), col, 2.2)


# ==============================================================================
# 4. OVERHEAD CANOPY STATUS BAR MFD (512x112): TACTICAL ANNUNCIATOR DISPLAY
# ==============================================================================
class OverheadStatusControl extends Control:
	var elapsed: float = 0.0
	var cloak_active: bool = false
	var cloak_amount: float = 0.0
	var wave: int = 1
	var score: int = 0
	var kills: int = 0
	var ambush_kills: int = 0
	var active_targets: int = 0
	var total_wave_targets: int = 0
	var ambush_window: float = 0.0
	var has_lock: bool = false
	var lock_distance: float = 0.0
	var gear_deployed: bool = false
	var gear_amount: float = 0.0
	var in_approach: bool = false
	var in_hangar: bool = false
	var is_landed: bool = false
	var alignment_ok: bool = false
	var hatch_amount: float = 0.0
	var muted: bool = false
	var hit_flash: float = 0.0

	func _draw() -> void:
		var font: Font = ThemeDB.fallback_font
		var c: float = clampf(cloak_amount, 0.0, 1.0)
		var engaged: bool = cloak_active or c > 0.15

		var bg_col: Color = Color(0.014, 0.008, 0.010).lerp(Color(0.005, 0.017, 0.028), c)
		var primary: Color = Color(0.96, 0.38, 0.16).lerp(Color(0.18, 0.92, 1.0), c)
		var accent: Color = Color(1.0, 0.74, 0.28).lerp(Color(0.68, 0.98, 1.0), c)
		var ok_col := Color(0.24, 1.0, 0.50)
		var warn_col := Color(1.0, 0.74, 0.22)
		var cyan_col := Color(0.22, 0.95, 1.0)

		draw_rect(Rect2(Vector2.ZERO, size), bg_col, true)
		for y_px in range(0, int(size.y), 3):
			draw_line(Vector2(0.0, float(y_px)), Vector2(size.x, float(y_px)), Color(0.0, 0.0, 0.0, 0.18), 1.0)

		var border_col: Color = primary.lerp(Color(1.0, 0.16, 0.12), hit_flash * 0.85)
		draw_rect(Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0), Color(border_col.r, border_col.g, border_col.b, 0.52), false, 1.5)
		_draw_corner_brackets(Rect2(6.0, 6.0, size.x - 12.0, size.y - 12.0), 11.0, border_col)

		# Dividers separating Left Tactical / Center Annunciator / Right Lamps
		var div_l: float = 186.0
		var div_r: float = 368.0
		draw_line(Vector2(div_l, 10.0), Vector2(div_l, size.y - 10.0), Color(primary.r, primary.g, primary.b, 0.42), 1.3)
		draw_line(Vector2(div_r, 10.0), Vector2(div_r, size.y - 10.0), Color(primary.r, primary.g, primary.b, 0.42), 1.3)

		# ----------------------------------------------------------------------
		# LEFT BLOCK: WAVE | TGT | SCORE | KILLS | AMBUSH
		# ----------------------------------------------------------------------
		var tot_tgt: int = maxi(total_wave_targets, active_targets)
		draw_string(font, Vector2(14.0, 33.0), "WAVE %02d" % maxi(wave, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, accent)
		draw_string(font, Vector2(96.0, 33.0), "TGT %02d/%02d" % [maxi(active_targets, 0), tot_tgt], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.94, 0.88))

		draw_rect(Rect2(13.0, 42.0, 165.0, 24.0), Color(primary.r, primary.g, primary.b, 0.12), true)
		draw_rect(Rect2(13.0, 42.0, 165.0, 24.0), Color(primary.r, primary.g, primary.b, 0.36), false, 1.0)
		draw_string(font, Vector2(19.0, 59.0), "SCORE %06d" % maxi(score, 0), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.84, 0.98, 1.0))

		draw_string(font, Vector2(14.0, 91.0), "KILLS %02d" % maxi(kills, 0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ok_col)
		draw_string(font, Vector2(94.0, 91.0), "AMBUSH %02d" % maxi(ambush_kills, 0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, cyan_col)

		# ----------------------------------------------------------------------
		# CENTER BLOCK: LIVE MODE / STATUS ANNUNCIATOR BADGE
		# ----------------------------------------------------------------------
		var mode_line1: String
		var mode_line2: String
		var mode_col: Color
		var should_pulse: bool = false

		if is_landed:
			mode_line1 = "MAG-LOCKED"
			mode_line2 = "[E] EXIT HATCH"
			mode_col = ok_col
			should_pulse = true
		elif gear_deployed and (in_hangar or in_approach):
			if alignment_ok:
				mode_line1 = "PAD 01 ALIGNED"
				mode_line2 = "DESCEND [SHIFT]"
				mode_col = ok_col
			else:
				mode_line1 = "GEAR DOWN"
				mode_line2 = "ALIGN PAD 01"
				mode_col = warn_col
				should_pulse = true
		elif in_hangar or in_approach:
			mode_line1 = "STATION APPROACH"
			mode_line2 = "[G] DEPLOY GEAR"
			mode_col = cyan_col
			should_pulse = true
		elif engaged:
			mode_line1 = "STYGIUM CLOAK"
			mode_line2 = "ACTIVE STEALTH"
			mode_col = cyan_col
			should_pulse = true
		elif ambush_window > 0.05:
			mode_line1 = "AMBUSH STRIKE"
			mode_line2 = "2X BONUS %.1fS" % ambush_window
			mode_col = Color(1.0, 0.88, 0.36)
			should_pulse = true
		elif hit_flash > 0.15:
			mode_line1 = "IMPACT ALERT"
			mode_line2 = "EVADE FIRE"
			mode_col = Color(1.0, 0.24, 0.18)
			should_pulse = true
		else:
			mode_line1 = "COMBAT READY"
			mode_line2 = ("LOCK // %dM" % int(roundf(maxf(lock_distance, 0.0)))) if has_lock else "TIE/PH PHANTOM"
			mode_col = ok_col if has_lock else accent

		var pulse_val: float = (0.72 + 0.28 * sin(elapsed * 6.5)) if should_pulse else 0.92
		var badge_rect := Rect2(194.0, 14.0, 166.0, 84.0)
		draw_rect(badge_rect, Color(mode_col.r, mode_col.g, mode_col.b, 0.14 * pulse_val), true)
		draw_rect(badge_rect, Color(mode_col.r, mode_col.g, mode_col.b, 0.84 * pulse_val), false, 1.5)
		# Top & bottom accent bars inside badge
		draw_rect(Rect2(badge_rect.position.x, badge_rect.position.y, badge_rect.size.x, 4.0), Color(mode_col.r, mode_col.g, mode_col.b, 0.85), true)
		draw_rect(Rect2(badge_rect.position.x, badge_rect.end.y - 4.0, badge_rect.size.x, 4.0), Color(mode_col.r, mode_col.g, mode_col.b, 0.55), true)

		draw_string(font, Vector2(badge_rect.position.x, 51.0), mode_line1, HORIZONTAL_ALIGNMENT_CENTER, badge_rect.size.x, 15, mode_col)
		draw_line(Vector2(badge_rect.position.x + 14.0, 61.0), Vector2(badge_rect.end.x - 14.0, 61.0), Color(mode_col.r, mode_col.g, mode_col.b, 0.38), 1.0)
		draw_string(font, Vector2(badge_rect.position.x, 82.0), mode_line2, HORIZONTAL_ALIGNMENT_CENTER, badge_rect.size.x, 13, Color(0.92, 0.98, 1.0))

		# ----------------------------------------------------------------------
		# RIGHT BLOCK: [G] GEAR LAMP | [E] HATCH LAMP | AUDIO MICRO-INDICATOR
		# ----------------------------------------------------------------------
		# Row 1: [G] GEAR lamp
		var gear_lbl: String
		var gear_col: Color
		var gear_lit: bool = true
		if is_landed:
			gear_lbl = "LOCKED"
			gear_col = ok_col
		elif gear_deployed and gear_amount >= 0.95:
			gear_lbl = "DOWN"
			gear_col = ok_col
		elif gear_amount > 0.05 and gear_amount < 0.95:
			gear_lbl = "TRANS"
			gear_col = warn_col
		else:
			gear_lbl = "UP"
			gear_col = Color(0.56, 0.66, 0.74)
			gear_lit = false
		_draw_lamp_row(font, 14.0, "[G] GEAR", gear_lbl, gear_col, gear_lit)

		# Row 2: [E] HATCH lamp
		var hatch_lbl: String
		var hatch_col: Color
		var hatch_lit: bool = true
		if hatch_amount > 0.08:
			hatch_lbl = "OPEN"
			hatch_col = cyan_col
		elif is_landed:
			hatch_lbl = "ARMED"
			hatch_col = Color(0.32, 0.98, 1.0)
		else:
			hatch_lbl = "SEALED"
			hatch_col = Color(0.56, 0.66, 0.74)
			hatch_lit = false
		_draw_lamp_row(font, 45.0, "[E] HATCH", hatch_lbl, hatch_col, hatch_lit)

		# Row 3: AUDIO micro-indicator
		var aud_lbl: String = "MUTE" if muted else "ON"
		var aud_col: Color = Color(1.0, 0.34, 0.22) if muted else Color(0.30, 0.96, 0.56)
		_draw_lamp_row(font, 76.0, "AUDIO", aud_lbl, aud_col, true)

		if hit_flash > 0.05:
			draw_rect(Rect2(2.0, 2.0, size.x - 4.0, size.y - 4.0), Color(1.0, 0.16, 0.12, hit_flash * 0.72), false, 3.0)

	func _draw_lamp_row(font: Font, y_top: float, label_txt: String, state_txt: String, col: Color, lit: bool) -> void:
		draw_string(font, Vector2(375.0, y_top + 16.5), label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.84, 0.92, 0.96))
		var pill := Rect2(440.0, y_top + 1.0, 58.0, 21.0)
		var fill_a: float = 0.24 if lit else 0.07
		var border_a: float = 0.90 if lit else 0.42
		draw_rect(pill, Color(col.r, col.g, col.b, fill_a), true)
		draw_rect(pill, Color(col.r, col.g, col.b, border_a), false, 1.2)
		draw_string(font, Vector2(pill.position.x, y_top + 16.0), state_txt, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 11, col)

	func _draw_corner_brackets(rect: Rect2, len_px: float, col: Color) -> void:
		var x0: float = rect.position.x
		var y0: float = rect.position.y
		var x1: float = rect.end.x
		var y1: float = rect.end.y
		draw_line(Vector2(x0, y0), Vector2(x0 + len_px, y0), col, 2.0)
		draw_line(Vector2(x0, y0), Vector2(x0, y0 + len_px), col, 2.0)
		draw_line(Vector2(x1, y0), Vector2(x1 - len_px, y0), col, 2.0)
		draw_line(Vector2(x1, y0), Vector2(x1, y0 + len_px), col, 2.0)
		draw_line(Vector2(x0, y1), Vector2(x0 + len_px, y1), col, 2.0)
		draw_line(Vector2(x0, y1), Vector2(x0, y1 - len_px), col, 2.0)
		draw_line(Vector2(x1, y1), Vector2(x1 - len_px, y1), col, 2.0)
		draw_line(Vector2(x1, y1), Vector2(x1, y1 - len_px), col, 2.0)
