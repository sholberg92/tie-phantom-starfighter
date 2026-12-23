class_name CockpitInterior
extends Node3D

## High-Fidelity Tactile 3D Imperial TIE/ph Phantom Cockpit Interior.
## Built around verified GLB cockpit coordinates so the pilot sits at
## GameConfig.COCKPIT_EYE_LOCAL = Vector3(0.0, 0.24, 0.04) looking out
## cleanly through the octagonal front glass (z = -1.373) and side canopy panes.
## All lower dash/console geometry stays strictly at y <= 0.08, and the slim
## overhead tactical annunciator brow stays strictly at y >= 0.50.

const HOLO_BASE_POS := Vector3(0.0, 0.20, -1.06)
const YOKE_PIVOT_POS := Vector3(0.0, -0.40, -0.44)
const THROTTLE_BASE_POS := Vector3(-0.46, -0.25, -0.40)
const GEAR_PANEL_POS := Vector3(0.43, -0.225, -0.465)

var _displays: CockpitDisplays

# Procedural PBR textures (generated once at _ready)
var _tex_durasteel_albedo: ImageTexture
var _tex_durasteel_rough: ImageTexture
var _tex_durasteel_normal: ImageTexture
var _tex_knurl_rough: ImageTexture
var _tex_knurl_normal: ImageTexture

# Shared Imperial PBR materials
var _mat_gunmetal: StandardMaterial3D
var _mat_alloy_dark: StandardMaterial3D
var _mat_trim_steel: StandardMaterial3D
var _mat_matte_well: StandardMaterial3D
var _mat_rubber_grip: StandardMaterial3D
var _mat_cable_braid: StandardMaterial3D
var _mat_guard_crimson: StandardMaterial3D
var _mat_glass_shroud: StandardMaterial3D

# Crisp restrained emissive indicator materials (tuned below 1.85 bloom threshold)
var _mat_pip_red: StandardMaterial3D
var _mat_pip_amber: StandardMaterial3D
var _mat_pip_white: StandardMaterial3D
var _mat_pip_cyan: StandardMaterial3D
var _mat_pip_green: StandardMaterial3D
var _mat_pip_gold: StandardMaterial3D
var _mat_trigger_red: StandardMaterial3D
var _mat_yoke_lock_led: StandardMaterial3D
var _mat_yoke_wep_led: StandardMaterial3D
var _mat_throttle_glow: StandardMaterial3D
var _mat_power_wep: StandardMaterial3D
var _mat_power_eng: StandardMaterial3D
var _mat_power_clk: StandardMaterial3D
var _mat_crystal_outer: StandardMaterial3D
var _mat_crystal_core: StandardMaterial3D
var _mat_holo_main: StandardMaterial3D
var _mat_holo_lock: StandardMaterial3D
var _mat_holo_hit: StandardMaterial3D
var _mat_gear_led: StandardMaterial3D
var _mat_hatch_led: StandardMaterial3D

# Animated nodes
var _yoke_pivot: Node3D
var _yoke_recoil: Node3D
var _throttle_lever: Node3D
var _gear_lever_pivot: Node3D
var _hatch_toggle_pivot: Node3D
var _crystal_spin: Node3D
var _crystal_ring_a: MeshInstance3D
var _crystal_ring_b: MeshInstance3D
var _holo_root: Node3D
var _holo_lock_diamond: Node3D
var _holo_hit_diamond: Node3D

# Dynamic cockpit lights (kept subtle <= 0.75)
var _ambient_dash_light: OmniLight3D
var _laser_flash_light: OmniLight3D
var _cloak_bounce_light: OmniLight3D

# Smoothed animation state
var _smooth_pitch: float = 0.0
var _smooth_yaw: float = 0.0
var _smooth_roll: float = 0.0
var _smooth_throttle: float = 0.5
var _smooth_gear: float = 0.0
var _smooth_hatch: float = 0.0
var _smooth_aim: Vector2 = Vector2.ZERO
var _smooth_lock: float = 0.0
var _elapsed: float = 0.0


func _ready() -> void:
	name = "CockpitInterior"
	_generate_procedural_textures()
	_build_materials()
	_build_displays()
	_build_dash_and_consoles()
	_build_overhead_status_brow()
	_build_window_strut_trim()
	_build_control_yoke()
	_build_throttle_and_stygium_core()
	_build_gear_and_hatch_controls()
	_build_holographic_gunsight()
	_build_cockpit_lights()
	if _displays != null:
		_displays.set_displays_active(visible)


func set_camera_mode(mode: int) -> void:
	var in_cockpit: bool = (mode == GameConfig.CameraMode.COCKPIT)
	visible = in_cockpit
	if _displays != null:
		_displays.set_displays_active(in_cockpit)
	if not in_cockpit:
		if _laser_flash_light != null:
			_laser_flash_light.light_energy = 0.0
		if _cloak_bounce_light != null:
			_cloak_bounce_light.light_energy = 0.0


func update_cockpit(delta: float, state: Dictionary) -> void:
	if not visible:
		return

	_elapsed += delta
	var dt_smooth: float = clampf(delta * 14.0, 0.0, 1.0)

	var pitch_in: float = clampf(_get_float(state, "pitch_input", 0.0), -1.0, 1.0)
	var yaw_in: float = clampf(_get_float(state, "yaw_input", 0.0), -1.0, 1.0)
	var roll_in: float = clampf(_get_float(state, "roll_input", 0.0), -1.0, 1.0)
	var aim_ndc: Vector2 = _get_vec2(state, "aim_ndc", Vector2.ZERO)
	var throttle: float = clampf(_get_float(state, "throttle", 0.5), 0.0, 1.0)
	var is_boosting: bool = _get_bool(state, "is_boosting", false)
	var cloak_active: bool = _get_bool(state, "cloak_active", false)
	var cloak_amount: float = clampf(_get_float(state, "cloak_amount", 0.0), 0.0, 1.0)
	var cloak_energy: float = _norm_stat(_get_float(state, "cloak_energy", 1.0))
	var weapon_energy: float = _norm_stat(_get_float(state, "weapon_energy", 1.0))
	var fire_flash: float = clampf(_get_float(state, "fire_flash", 0.0), 0.0, 1.0)
	var has_lock: bool = _get_bool(state, "has_lock", false)
	var hit_flash: float = clampf(_get_float(state, "hit_flash", 0.0), 0.0, 1.0)
	var gear_deployed: bool = _get_bool(state, "gear_deployed", false)
	var gear_amount: float = clampf(_get_float(state, "gear_amount", 1.0 if gear_deployed else 0.0), 0.0, 1.0)
	var is_landed: bool = _get_bool(state, "is_landed", false)
	var hatch_amount: float = clampf(_get_float(state, "hatch_amount", 0.0), 0.0, 1.0)

	# 1. Update live 4-screen diegetic SubViewport displays
	if _displays != null:
		_displays.update_displays(delta, state)

	# 2. Animate Imperial Twin-Grip Control Yoke
	_smooth_pitch = lerpf(_smooth_pitch, pitch_in, dt_smooth)
	_smooth_yaw = lerpf(_smooth_yaw, yaw_in, dt_smooth)
	_smooth_roll = lerpf(_smooth_roll, roll_in, dt_smooth)

	if _yoke_pivot != null:
		_yoke_pivot.rotation = Vector3(
			deg_to_rad(_smooth_pitch * -14.0),
			deg_to_rad(_smooth_yaw * -10.0),
			deg_to_rad(_smooth_roll * -22.0)
		)
	if _yoke_recoil != null:
		_yoke_recoil.position.z = fire_flash * 0.015

	if _mat_trigger_red != null:
		_mat_trigger_red.emission_energy_multiplier = 1.25 + fire_flash * 1.65

	if _mat_yoke_lock_led != null:
		var lock_col: Color = Color(0.24, 1.0, 0.46) if has_lock else Color(0.90, 0.44, 0.14)
		_mat_yoke_lock_led.albedo_color = lock_col
		_mat_yoke_lock_led.emission = lock_col
		_mat_yoke_lock_led.emission_energy_multiplier = (1.75 + 0.15 * sin(_elapsed * 12.0)) if has_lock else 1.15

	if _mat_yoke_wep_led != null:
		var wep_col: Color = Color(0.28, 0.96, 0.48) if weapon_energy > 0.25 else Color(1.0, 0.22, 0.14)
		_mat_yoke_wep_led.albedo_color = wep_col
		_mat_yoke_wep_led.emission = wep_col
		_mat_yoke_wep_led.emission_energy_multiplier = lerpf(1.05, 1.65, weapon_energy) + fire_flash * 0.45

	# 3. Animate Left Throttle Quadrant & Power Distribution Strip
	var target_thr: float = 1.14 if is_boosting else throttle
	_smooth_throttle = lerpf(_smooth_throttle, target_thr, clampf(delta * 10.0, 0.0, 1.0))
	if _throttle_lever != null:
		# Slide from aft (+0.078) to forward (-0.078), plus boost detent
		_throttle_lever.position.z = lerpf(0.078, -0.078, _smooth_throttle)
		_throttle_lever.rotation_degrees.x = lerpf(15.0, -19.0, clampf(_smooth_throttle, 0.0, 1.15))

	if _mat_throttle_glow != null:
		var in_sweet_spot: bool = (not is_boosting) and absf(throttle - 0.5) < 0.08
		var thr_col: Color
		if is_boosting:
			thr_col = Color(1.0, 0.24, 0.08)
		elif in_sweet_spot:
			thr_col = Color(1.0, 0.88, 0.52)
		else:
			thr_col = Color(1.0, 0.56, 0.14).lerp(Color(1.0, 0.34, 0.08), throttle)
		_mat_throttle_glow.albedo_color = thr_col
		_mat_throttle_glow.emission = thr_col
		_mat_throttle_glow.emission_energy_multiplier = (2.1 + sin(_elapsed * 20.0) * 0.25) if is_boosting else (1.25 + throttle * 0.45)

	if _mat_power_wep != null:
		_mat_power_wep.emission_energy_multiplier = lerpf(0.95, 1.65, weapon_energy)
	if _mat_power_eng != null:
		_mat_power_eng.emission_energy_multiplier = 1.78 if is_boosting else lerpf(1.05, 1.60, throttle)
	if _mat_power_clk != null:
		_mat_power_clk.emission_energy_multiplier = lerpf(0.90, 1.75, maxf(cloak_amount, cloak_energy * 0.65))

	# 3b. Animate Physical Landing Gear Actuator Lever & Ventral Hatch Release Toggle
	var gear_target: float = clampf(gear_amount, 0.0, 1.0)
	_smooth_gear = lerpf(_smooth_gear, gear_target, clampf(delta * 10.0, 0.0, 1.0))
	if _gear_lever_pivot != null:
		# Smoothly tilts forward (-24 deg) when deployed, back (+24 deg) when retracted
		_gear_lever_pivot.rotation_degrees.x = lerpf(24.0, -24.0, _smooth_gear)

	if _mat_gear_led != null:
		if is_landed or (gear_deployed and gear_amount >= 0.96):
			var lock_green := Color(0.20, 1.0, 0.44)
			_mat_gear_led.albedo_color = lock_green
			_mat_gear_led.emission = lock_green
			_mat_gear_led.emission_energy_multiplier = 1.72 if is_landed else 1.56
		elif gear_amount > 0.04 and gear_amount < 0.96:
			var trans_amber := Color(1.0, 0.64, 0.14)
			_mat_gear_led.albedo_color = trans_amber
			_mat_gear_led.emission = trans_amber
			_mat_gear_led.emission_energy_multiplier = 1.38 + 0.32 * sin(_elapsed * 10.0)
		else:
			var dim_off := Color(0.11, 0.13, 0.16)
			_mat_gear_led.albedo_color = dim_off
			_mat_gear_led.emission = dim_off
			_mat_gear_led.emission_energy_multiplier = 0.12

	var hatch_target: float = maxf(hatch_amount, 0.35 if is_landed else 0.0)
	_smooth_hatch = lerpf(_smooth_hatch, hatch_target, clampf(delta * 10.0, 0.0, 1.0))
	if _hatch_toggle_pivot != null:
		_hatch_toggle_pivot.rotation_degrees.x = lerpf(22.0, -28.0, _smooth_hatch)

	if _mat_hatch_led != null:
		if hatch_amount > 0.06:
			var open_cyan := Color(0.54, 1.0, 1.0)
			_mat_hatch_led.albedo_color = open_cyan
			_mat_hatch_led.emission = open_cyan
			_mat_hatch_led.emission_energy_multiplier = 1.78
		elif is_landed:
			var armed_cyan := Color(0.18, 0.94, 1.0)
			_mat_hatch_led.albedo_color = armed_cyan
			_mat_hatch_led.emission = armed_cyan
			_mat_hatch_led.emission_energy_multiplier = 1.48 + 0.24 * sin(_elapsed * 5.5)
		else:
			var sealed_col := Color(0.14, 0.17, 0.22)
			_mat_hatch_led.albedo_color = sealed_col
			_mat_hatch_led.emission = sealed_col
			_mat_hatch_led.emission_energy_multiplier = 0.14

	# 4. Animate Spinning Stygium Crystal Cloak Core
	var cloak_drive: float = maxf(cloak_amount, 0.25 if cloak_active else 0.0)
	var spin_rate: float = lerpf(0.85, 11.5, cloak_drive)
	if _crystal_spin != null:
		_crystal_spin.rotate_y(delta * spin_rate)
		_crystal_spin.position.y = 0.044 + sin(_elapsed * lerpf(2.2, 12.0, cloak_drive)) * 0.0035
	if _crystal_ring_a != null:
		_crystal_ring_a.rotate_z(delta * lerpf(0.55, 6.2, cloak_drive))
		_crystal_ring_a.rotate_x(delta * lerpf(0.25, 2.4, cloak_drive))
	if _crystal_ring_b != null:
		_crystal_ring_b.rotate_y(-delta * lerpf(0.70, 7.5, cloak_drive))
		_crystal_ring_b.rotate_z(-delta * lerpf(0.30, 3.0, cloak_drive))

	var pulse: float = 0.88 + 0.12 * sin(_elapsed * lerpf(2.8, 15.0, cloak_drive))
	var standby_col := Color(0.12, 0.36, 0.78)
	var active_col := Color(0.14, 0.94, 1.0)
	var crys_col: Color = standby_col.lerp(active_col, cloak_drive)
	if _mat_crystal_outer != null:
		_mat_crystal_outer.albedo_color = Color(crys_col.r, crys_col.g, crys_col.b, lerpf(0.72, 0.88, cloak_drive))
		_mat_crystal_outer.emission = crys_col
		_mat_crystal_outer.emission_energy_multiplier = lerpf(0.55 * (0.4 + 0.6 * cloak_energy), 2.85, cloak_drive) * pulse
	if _mat_crystal_core != null:
		_mat_crystal_core.emission = Color(0.38, 0.88, 1.0).lerp(Color(0.78, 1.0, 1.0), cloak_drive)
		_mat_crystal_core.emission_energy_multiplier = lerpf(0.95, 3.65, cloak_drive) * pulse
	if _mat_pip_cyan != null:
		_mat_pip_cyan.emission = crys_col
		_mat_pip_cyan.emission_energy_multiplier = lerpf(1.10, 1.78, cloak_drive)

	# 5. Animate Projected Holographic Gunsight (locked tight to boresight)
	_smooth_aim = _smooth_aim.lerp(Vector2(clampf(aim_ndc.x, -1.0, 1.0), clampf(aim_ndc.y, -1.0, 1.0)), clampf(delta * 16.0, 0.0, 1.0))
	_smooth_lock = lerpf(_smooth_lock, 1.0 if has_lock else 0.0, clampf(delta * 12.0, 0.0, 1.0))

	if _holo_root != null:
		_holo_root.position = HOLO_BASE_POS + Vector3(_smooth_aim.x * 0.022, -_smooth_aim.y * 0.015, 0.0)

	if _mat_holo_main != null:
		var base_reticle: Color = Color(1.0, 0.38, 0.16, 0.72).lerp(Color(0.24, 0.92, 1.0, 0.80), cloak_amount * 0.65)
		var lock_reticle := Color(0.26, 1.0, 0.46, 0.90)
		_mat_holo_main.albedo_color = base_reticle.lerp(lock_reticle, _smooth_lock)

	if _holo_lock_diamond != null:
		_holo_lock_diamond.visible = _smooth_lock > 0.03
		var lock_scale: float = lerpf(1.38, 0.94 + sin(_elapsed * 10.0) * 0.035, _smooth_lock)
		_holo_lock_diamond.scale = Vector3.ONE * lock_scale
		_holo_lock_diamond.rotation.z = deg_to_rad(45.0) + sin(_elapsed * 3.5) * 0.05
	if _mat_holo_lock != null:
		var l_col: Color = Color(1.0, 0.28, 0.18, 0.92).lerp(Color(0.26, 1.0, 0.46, 0.92), 0.5 + 0.5 * sin(_elapsed * 14.0))
		l_col.a *= _smooth_lock
		_mat_holo_lock.albedo_color = l_col

	if _holo_hit_diamond != null:
		_holo_hit_diamond.visible = hit_flash > 0.02
		var hit_s: float = lerpf(1.32, 0.86, hit_flash)
		_holo_hit_diamond.scale = Vector3.ONE * hit_s
	if _mat_holo_hit != null:
		_mat_holo_hit.albedo_color = Color(1.0, 0.92, 0.34, hit_flash * 0.92)

	# 6. Dynamic Cockpit Lighting (all strictly <= 0.75)
	if _ambient_dash_light != null:
		_ambient_dash_light.light_energy = minf(lerpf(0.52, 0.22, cloak_amount) + hit_flash * 0.22, 0.74)
		_ambient_dash_light.light_color = Color(1.0, 0.40, 0.20).lerp(Color(1.0, 0.18, 0.12), hit_flash * 0.65)

	if _laser_flash_light != null:
		_laser_flash_light.light_energy = fire_flash * 0.62

	if _cloak_bounce_light != null:
		var shimmer: float = 0.92 + 0.08 * sin(_elapsed * 14.0)
		_cloak_bounce_light.light_energy = minf((0.06 * cloak_energy + 0.58 * cloak_amount) * shimmer, 0.70)


# ==============================================================================
# PROCEDURAL MICRO-DETAIL PBR TEXTURE GENERATION
# ==============================================================================
func _generate_procedural_textures() -> void:
	# 1. Seamless 256x256 brushed & weathered Imperial durasteel (albedo, roughness, Sobel normal)
	const SZ: int = 256
	const MASK: int = 255
	var total: int = SZ * SZ

	var height_map := PackedFloat32Array()
	height_map.resize(total)

	# Row-coherent horizontal brushing streaks (seamless in Y)
	var row_brush := PackedFloat32Array()
	row_brush.resize(SZ)
	for y in range(SZ):
		var h1: float = _hash_int(y * 17 + 31)
		var h2: float = _hash_int((y >> 1) * 53 + 97)
		var h3: float = _hash_int(((y + 1) & MASK) * 17 + 31)
		row_brush[y] = (h1 * 0.45 + h2 * 0.35 + h3 * 0.20) - 0.5

	# Low-frequency 32x32 seamless wear/grime grid
	const COARSE: int = 32
	var coarse_grid := PackedFloat32Array()
	coarse_grid.resize(COARSE * COARSE)
	for i in range(COARSE * COARSE):
		coarse_grid[i] = _hash_int(i * 193 + 733)

	var albedo_bytes := PackedByteArray()
	albedo_bytes.resize(total * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(total * 3)

	for y in range(SZ):
		var cy0: int = (y >> 3) & 31
		var cy1: int = (cy0 + 1) & 31
		var fy: float = float(y & 7) / 8.0
		var sy: float = fy * fy * (3.0 - 2.0 * fy)
		var rb: float = row_brush[y]

		# Panel seam proximity along Y (seams at y = 0 and y = 128)
		var dy_seam: int = mini(mini(y, SZ - y), absi(y - 128))
		var y_seam_groove: float = 0.0
		var y_seam_wear: float = 0.0
		if dy_seam <= 1:
			y_seam_groove = 1.0 - float(dy_seam) * 0.45
		elif dy_seam <= 5:
			y_seam_wear = (1.0 - float(dy_seam - 1) / 4.0) * 0.55

		var row_off: int = y * SZ
		for x in range(SZ):
			var cx0: int = (x >> 3) & 31
			var cx1: int = (cx0 + 1) & 31
			var fx: float = float(x & 7) / 8.0
			var sx: float = fx * fx * (3.0 - 2.0 * fx)

			# Bilinear seamless coarse grime noise
			var n00: float = coarse_grid[cy0 * COARSE + cx0]
			var n10: float = coarse_grid[cy0 * COARSE + cx1]
			var n01: float = coarse_grid[cy1 * COARSE + cx0]
			var n11: float = coarse_grid[cy1 * COARSE + cx1]
			var grime: float = lerpf(lerpf(n00, n10, sx), lerpf(n01, n11, sx), sy)

			# Horizontal brushed metal micro-streaks (periodic in X)
			var brush_wave: float = sin(float(x) * (TAU / 64.0) + rb * 9.0) * 0.35 + sin(float(x) * (TAU / 32.0) - float(y) * 0.65) * 0.25
			var fine_grain: float = (_hash_int(x * 73 + y * 1513 + 19) - 0.5) * 0.22
			var brush: float = rb * 0.55 + brush_wave * 0.28 + fine_grain

			# Panel seam proximity along X (seams at x = 0 and x = 128)
			var dx_seam: int = mini(mini(x, SZ - x), absi(x - 128))
			var x_seam_groove: float = 0.0
			var x_seam_wear: float = 0.0
			if dx_seam <= 1:
				x_seam_groove = 1.0 - float(dx_seam) * 0.45
			elif dx_seam <= 4:
				x_seam_wear = (1.0 - float(dx_seam - 1) / 3.0) * 0.45

			var seam_groove: float = maxf(y_seam_groove, x_seam_groove)
			var edge_wear: float = maxf(y_seam_wear, x_seam_wear) * (0.45 + grime * 0.85)

			# Subtle periodic micro-scratches
			var diag_a: int = (x + y * 3) & MASK
			var diag_b: int = (x * 2 - y + 512) & MASK
			var scratch: float = 0.0
			if _hash_int(diag_a * 29 + 7) > 0.965 and _hash_int(((x >> 4) * 13 + (y >> 4) * 41)) > 0.58:
				scratch = 0.42
			elif _hash_int(diag_b * 37 + 11) > 0.972 and _hash_int(((x >> 3) * 19 + (y >> 3) * 23)) > 0.62:
				scratch = 0.34

			# Heightfield (0.0..1.0)
			var h: float = clampf(0.55 + brush * 0.16 + (grime - 0.5) * 0.14 - seam_groove * 0.44 - scratch * 0.18 + edge_wear * 0.06, 0.0, 1.0)
			height_map[row_off + x] = h

			# Albedo modulation (neutral bright base so StandardMaterial3D.albedo_color tints cleanly)
			var alb_val: float = clampf(0.84 + brush * 0.12 + (grime - 0.5) * 0.14 + edge_wear * 0.24 + scratch * 0.22 - seam_groove * 0.50, 0.22, 1.0)
			var alb_r: int = int(clampf(alb_val * 0.97, 0.0, 1.0) * 255.0)
			var alb_g: int = int(clampf(alb_val * 0.99, 0.0, 1.0) * 255.0)
			var alb_b: int = int(clampf(alb_val * 1.03, 0.0, 1.0) * 255.0)

			# Roughness: matte grime in recesses & seams, polished metal along brushed streaks & scratches
			var rough_val: float = clampf(0.66 + (0.5 - grime) * 0.22 - brush * 0.14 + seam_groove * 0.30 - edge_wear * 0.34 - scratch * 0.36, 0.18, 0.98)
			var r_byte: int = int(rough_val * 255.0)

			var b_idx: int = (row_off + x) * 3
			albedo_bytes[b_idx] = alb_r
			albedo_bytes[b_idx + 1] = alb_g
			albedo_bytes[b_idx + 2] = alb_b
			rough_bytes[b_idx] = r_byte
			rough_bytes[b_idx + 1] = r_byte
			rough_bytes[b_idx + 2] = r_byte

	# Sobel 3x3 normal map from seamless heightfield
	var normal_bytes := PackedByteArray()
	normal_bytes.resize(total * 3)
	var strength: float = 3.2

	for y in range(SZ):
		var ym: int = (y - 1) & MASK
		var yp: int = (y + 1) & MASK
		var rm: int = ym * SZ
		var r0: int = y * SZ
		var rp: int = yp * SZ
		for x in range(SZ):
			var xm: int = (x - 1) & MASK
			var xp: int = (x + 1) & MASK

			var tl: float = height_map[rm + xm]
			var tc: float = height_map[rm + x]
			var tr: float = height_map[rm + xp]
			var ml: float = height_map[r0 + xm]
			var mr: float = height_map[r0 + xp]
			var bl: float = height_map[rp + xm]
			var bc: float = height_map[rp + x]
			var br: float = height_map[rp + xp]

			var dx: float = (tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl)
			var dy: float = (bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr)

			var n := Vector3(-dx * strength, -dy * strength, 1.0).normalized()
			var b_idx: int = (r0 + x) * 3
			normal_bytes[b_idx] = int(clampf(n.x * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			normal_bytes[b_idx + 1] = int(clampf(n.y * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			normal_bytes[b_idx + 2] = int(clampf(n.z * 0.5 + 0.5, 0.0, 1.0) * 255.0)

	var img_alb: Image = Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGB8, albedo_bytes)
	img_alb.generate_mipmaps()
	_tex_durasteel_albedo = ImageTexture.create_from_image(img_alb)

	var img_rough: Image = Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGB8, rough_bytes)
	img_rough.generate_mipmaps()
	_tex_durasteel_rough = ImageTexture.create_from_image(img_rough)

	var img_norm: Image = Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGB8, normal_bytes)
	img_norm.generate_mipmaps()
	_tex_durasteel_normal = ImageTexture.create_from_image(img_norm)

	# 2. Compact 128x128 seamless diamond-knurled rubber texture for grips & boot
	const KSZ: int = 128
	const KMASK: int = 127
	var k_total: int = KSZ * KSZ
	var k_height := PackedFloat32Array()
	k_height.resize(k_total)
	var k_rough_bytes := PackedByteArray()
	k_rough_bytes.resize(k_total * 3)

	for y in range(KSZ):
		var r0: int = y * KSZ
		for x in range(KSZ):
			var u: float = float(x) / float(KSZ) * 16.0
			var v: float = float(y) / float(KSZ) * 16.0
			var d1: float = absf(fposmod(u + v, 1.0) - 0.5) * 2.0
			var d2: float = absf(fposmod(u - v + 32.0, 1.0) - 0.5) * 2.0
			var pyramid: float = clampf(1.0 - maxf(d1, d2), 0.0, 1.0)
			var grain: float = (_hash_int(x * 37 + y * 911) - 0.5) * 0.08
			var h: float = clampf(pyramid * 0.85 + grain + 0.08, 0.0, 1.0)
			k_height[r0 + x] = h
			var rv: int = int(clampf(0.94 - pyramid * 0.24, 0.45, 0.98) * 255.0)
			var bi: int = (r0 + x) * 3
			k_rough_bytes[bi] = rv
			k_rough_bytes[bi + 1] = rv
			k_rough_bytes[bi + 2] = rv

	var k_norm_bytes := PackedByteArray()
	k_norm_bytes.resize(k_total * 3)
	for y in range(KSZ):
		var ym: int = (y - 1) & KMASK
		var yp: int = (y + 1) & KMASK
		for x in range(KSZ):
			var xm: int = (x - 1) & KMASK
			var xp: int = (x + 1) & KMASK
			var dx: float = k_height[y * KSZ + xp] - k_height[y * KSZ + xm]
			var dy: float = k_height[yp * KSZ + x] - k_height[ym * KSZ + x]
			var n := Vector3(-dx * 3.8, -dy * 3.8, 1.0).normalized()
			var bi: int = (y * KSZ + x) * 3
			k_norm_bytes[bi] = int(clampf(n.x * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			k_norm_bytes[bi + 1] = int(clampf(n.y * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			k_norm_bytes[bi + 2] = int(clampf(n.z * 0.5 + 0.5, 0.0, 1.0) * 255.0)

	var img_kr: Image = Image.create_from_data(KSZ, KSZ, false, Image.FORMAT_RGB8, k_rough_bytes)
	img_kr.generate_mipmaps()
	_tex_knurl_rough = ImageTexture.create_from_image(img_kr)

	var img_kn: Image = Image.create_from_data(KSZ, KSZ, false, Image.FORMAT_RGB8, k_norm_bytes)
	img_kn.generate_mipmaps()
	_tex_knurl_normal = ImageTexture.create_from_image(img_kn)


static func _hash_int(n: int) -> float:
	var x: int = (n ^ 61) ^ (n >> 16)
	x = x + (x << 3)
	x = x ^ (x >> 4)
	x = (x * 668265261) & 0x7fffffff
	x = x ^ (x >> 15)
	return float(x & 0xffff) / 65535.0


# ==============================================================================
# MATERIAL BUILDER
# ==============================================================================
func _build_materials() -> void:
	# Brushed weathered Imperial durasteel (dash cowling, MFD hoods, side consoles)
	_mat_gunmetal = StandardMaterial3D.new()
	_mat_gunmetal.albedo_color = Color(0.115, 0.128, 0.148)
	_mat_gunmetal.albedo_texture = _tex_durasteel_albedo
	_mat_gunmetal.metallic = 0.68
	_mat_gunmetal.roughness = 0.86
	_mat_gunmetal.roughness_texture = _tex_durasteel_rough
	_mat_gunmetal.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_mat_gunmetal.normal_enabled = true
	_mat_gunmetal.normal_texture = _tex_durasteel_normal
	_mat_gunmetal.normal_scale = 0.72
	_mat_gunmetal.uv1_triplanar = true
	_mat_gunmetal.uv1_scale = Vector3(3.4, 3.4, 3.4)
	_mat_gunmetal.uv1_triplanar_sharpness = 2.5

	# Dark machined Imperial gunmetal alloy (bezels, canopy frame, yoke hub, throttle housing)
	_mat_alloy_dark = StandardMaterial3D.new()
	_mat_alloy_dark.albedo_color = Color(0.068, 0.078, 0.096)
	_mat_alloy_dark.albedo_texture = _tex_durasteel_albedo
	_mat_alloy_dark.metallic = 0.84
	_mat_alloy_dark.roughness = 0.60
	_mat_alloy_dark.roughness_texture = _tex_durasteel_rough
	_mat_alloy_dark.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_mat_alloy_dark.normal_enabled = true
	_mat_alloy_dark.normal_texture = _tex_durasteel_normal
	_mat_alloy_dark.normal_scale = 0.62
	_mat_alloy_dark.uv1_triplanar = true
	_mat_alloy_dark.uv1_scale = Vector3(4.5, 4.5, 4.5)
	_mat_alloy_dark.uv1_triplanar_sharpness = 2.5

	# Brushed titanium/durasteel trim (hex bolts, rivets, toggle guards, clamp accents, struts)
	_mat_trim_steel = StandardMaterial3D.new()
	_mat_trim_steel.albedo_color = Color(0.24, 0.27, 0.32)
	_mat_trim_steel.albedo_texture = _tex_durasteel_albedo
	_mat_trim_steel.metallic = 0.90
	_mat_trim_steel.roughness = 0.52
	_mat_trim_steel.roughness_texture = _tex_durasteel_rough
	_mat_trim_steel.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_mat_trim_steel.normal_enabled = true
	_mat_trim_steel.normal_texture = _tex_durasteel_normal
	_mat_trim_steel.normal_scale = 0.45
	_mat_trim_steel.uv1_triplanar = true
	_mat_trim_steel.uv1_scale = Vector3(6.0, 6.0, 6.0)
	_mat_trim_steel.uv1_triplanar_sharpness = 2.5

	# Ultra-dark matte interior well (recessed louver voids, switch wells, screen surround)
	_mat_matte_well = StandardMaterial3D.new()
	_mat_matte_well.albedo_color = Color(0.018, 0.020, 0.024)
	_mat_matte_well.metallic = 0.15
	_mat_matte_well.roughness = 0.94

	# Diamond-knurled rubberized flight grips & bellows boot
	_mat_rubber_grip = StandardMaterial3D.new()
	_mat_rubber_grip.albedo_color = Color(0.052, 0.056, 0.064)
	_mat_rubber_grip.metallic = 0.14
	_mat_rubber_grip.roughness = 0.94
	_mat_rubber_grip.roughness_texture = _tex_knurl_rough
	_mat_rubber_grip.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_mat_rubber_grip.normal_enabled = true
	_mat_rubber_grip.normal_texture = _tex_knurl_normal
	_mat_rubber_grip.normal_scale = 0.85
	_mat_rubber_grip.uv1_triplanar = true
	_mat_rubber_grip.uv1_scale = Vector3(7.5, 7.5, 7.5)

	# Braided dark armored power conduit sheath
	_mat_cable_braid = StandardMaterial3D.new()
	_mat_cable_braid.albedo_color = Color(0.045, 0.050, 0.060)
	_mat_cable_braid.metallic = 0.35
	_mat_cable_braid.roughness = 0.72
	_mat_cable_braid.normal_enabled = true
	_mat_cable_braid.normal_texture = _tex_knurl_normal
	_mat_cable_braid.normal_scale = 0.65
	_mat_cable_braid.uv1_triplanar = true
	_mat_cable_braid.uv1_scale = Vector3(9.0, 9.0, 9.0)

	# Anodized Imperial crimson metal (trigger guards & safety switch covers)
	_mat_guard_crimson = StandardMaterial3D.new()
	_mat_guard_crimson.albedo_color = Color(0.46, 0.075, 0.065)
	_mat_guard_crimson.metallic = 0.72
	_mat_guard_crimson.roughness = 0.38

	# Frosted containment glass cylinder around the Stygium crystal
	_mat_glass_shroud = StandardMaterial3D.new()
	_mat_glass_shroud.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_glass_shroud.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mat_glass_shroud.albedo_color = Color(0.68, 0.90, 1.0, 0.17)
	_mat_glass_shroud.metallic = 0.12
	_mat_glass_shroud.roughness = 0.14
	_mat_glass_shroud.rim_enabled = true
	_mat_glass_shroud.rim = 0.65
	_mat_glass_shroud.rim_tint = 0.75

	# Crisp Star Wars backlit indicator pips (1.15 - 1.70 energy; stays razor sharp under 1.85 bloom)
	_mat_pip_red = _make_emissive_mat(Color(1.0, 0.18, 0.13), 1.55)
	_mat_pip_amber = _make_emissive_mat(Color(1.0, 0.62, 0.16), 1.48)
	_mat_pip_white = _make_emissive_mat(Color(0.88, 0.94, 1.0), 1.32)
	_mat_pip_cyan = _make_emissive_mat(Color(0.18, 0.86, 1.0), 1.35)
	_mat_pip_green = _make_emissive_mat(Color(0.20, 0.94, 0.44), 1.38)
	_mat_pip_gold = _make_emissive_mat(Color(1.0, 0.86, 0.42), 1.65)
	_mat_trigger_red = _make_emissive_mat(Color(1.0, 0.15, 0.10), 1.30)
	_mat_yoke_lock_led = _make_emissive_mat(Color(0.90, 0.45, 0.14), 1.20)
	_mat_yoke_wep_led = _make_emissive_mat(Color(0.28, 0.96, 0.48), 1.35)
	_mat_throttle_glow = _make_emissive_mat(Color(1.0, 0.56, 0.16), 1.45)
	_mat_power_wep = _make_emissive_mat(Color(0.26, 0.96, 0.46), 1.35)
	_mat_power_eng = _make_emissive_mat(Color(1.0, 0.66, 0.18), 1.38)
	_mat_power_clk = _make_emissive_mat(Color(0.20, 0.88, 1.0), 1.35)

	_mat_crystal_outer = StandardMaterial3D.new()
	_mat_crystal_outer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_crystal_outer.albedo_color = Color(0.14, 0.48, 0.95, 0.78)
	_mat_crystal_outer.metallic = 0.24
	_mat_crystal_outer.roughness = 0.08
	_mat_crystal_outer.emission_enabled = true
	_mat_crystal_outer.emission = Color(0.12, 0.44, 0.92)
	_mat_crystal_outer.emission_energy_multiplier = 0.72

	_mat_crystal_core = StandardMaterial3D.new()
	_mat_crystal_core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_crystal_core.albedo_color = Color(0.70, 0.97, 1.0)
	_mat_crystal_core.emission_enabled = true
	_mat_crystal_core.emission = Color(0.45, 0.90, 1.0)
	_mat_crystal_core.emission_energy_multiplier = 1.15

	_mat_holo_main = _make_holo_mat(Color(1.0, 0.38, 0.16, 0.74))
	_mat_holo_lock = _make_holo_mat(Color(0.26, 1.0, 0.46, 0.0))
	_mat_holo_hit = _make_holo_mat(Color(1.0, 0.92, 0.34, 0.0))
	_mat_gear_led = _make_emissive_mat(Color(0.11, 0.13, 0.16), 0.12)
	_mat_hatch_led = _make_emissive_mat(Color(0.14, 0.17, 0.22), 0.14)


func _build_displays() -> void:
	_displays = CockpitDisplays.new()
	add_child(_displays)


# ==============================================================================
# MULTI-LAYERED IMPERIAL DASH, GLARE-SHIELD HOODS, CONSOLES & CONDUITS
# ==============================================================================
func _build_dash_and_consoles() -> void:
	var root := Node3D.new()
	root.name = "DashAndConsoles"
	add_child(root)

	# --- 1. Center MFD Deep Bezel, Recessed Frame & Armored Glare-Shield Coaming (ALL y <= 0.08) ---
	var center_bezel := Node3D.new()
	center_bezel.name = "CenterMFDBezel"
	center_bezel.position = CockpitDisplays.CENTER_MFD_POS
	center_bezel.rotation_degrees = CockpitDisplays.CENTER_MFD_ROT
	root.add_child(center_bezel)

	# Deep backing housing + dark matte inner well behind the 0.34 x 0.20 screen
	_add_box(center_bezel, Vector3(0.386, 0.222, 0.036), Vector3(0.0, -0.004, -0.022), Vector3.ZERO, _mat_alloy_dark)
	_add_box(center_bezel, Vector3(0.354, 0.208, 0.008), Vector3(0.0, -0.001, -0.005), Vector3.ZERO, _mat_matte_well)

	# Chamfered 4-bar armored bezel (top kept strictly <= world y = 0.079)
	_add_box(center_bezel, Vector3(0.388, 0.0055, 0.015), Vector3(0.0, 0.0995, -0.002), Vector3.ZERO, _mat_gunmetal)
	_add_box(center_bezel, Vector3(0.388, 0.020, 0.026), Vector3(0.0, -0.110, 0.002), Vector3.ZERO, _mat_gunmetal)
	_add_box(center_bezel, Vector3(0.018, 0.208, 0.024), Vector3(-0.181, -0.004, 0.002), Vector3.ZERO, _mat_gunmetal)
	_add_box(center_bezel, Vector3(0.018, 0.208, 0.024), Vector3(0.181, -0.004, 0.002), Vector3.ZERO, _mat_gunmetal)

	# Tapered side glare-shield cheeks flanking center MFD (protects screen contrast without blocking view)
	for side: float in [-1.0, 1.0]:
		_add_box(center_bezel, Vector3(0.010, 0.178, 0.042), Vector3(side * 0.193, -0.018, 0.014), Vector3(0.0, side * 6.0, 0.0), _mat_alloy_dark)
		_add_box(center_bezel, Vector3(0.006, 0.160, 0.008), Vector3(side * 0.188, -0.016, 0.014), Vector3.ZERO, _mat_trim_steel)
		# Corner hex-bolts on bezel face
		_add_hex_bolt(center_bezel, 0.0042, 0.006, Vector3(side * 0.181, 0.090, 0.014), Vector3(90.0, 0.0, 0.0), _mat_trim_steel)
		_add_hex_bolt(center_bezel, 0.0042, 0.006, Vector3(side * 0.181, -0.109, 0.015), Vector3(90.0, 0.0, 0.0), _mat_trim_steel)
		# Slim brushed steel upper corner gussets
		_add_box(center_bezel, Vector3(0.044, 0.0045, 0.007), Vector3(side * 0.156, 0.0995, 0.004), Vector3.ZERO, _mat_trim_steel)

	# Recessed dark housing + 6 crisp backlit Imperial rocker keys along lower bezel lip
	_add_box(center_bezel, Vector3(0.268, 0.013, 0.008), Vector3(0.0, -0.110, 0.013), Vector3.ZERO, _mat_matte_well)
	var center_pips: Array[StandardMaterial3D] = [_mat_pip_red, _mat_pip_amber, _mat_pip_white, _mat_pip_cyan, _mat_pip_amber, _mat_pip_red]
	for i in range(center_pips.size()):
		var px: float = -0.105 + float(i) * 0.042
		_add_box(center_bezel, Vector3(0.022, 0.009, 0.006), Vector3(px, -0.110, 0.015), Vector3.ZERO, _mat_alloy_dark)
		_add_box(center_bezel, Vector3(0.016, 0.0055, 0.005), Vector3(px, -0.110, 0.017), Vector3.ZERO, center_pips[i])

	# --- Armored Glare-Shield Coaming Deck with Ventilation Louver Slats (strictly y <= 0.078) ---
	# Slopes gently downward (-8 deg) toward the front glass so aft edge meets top bezel cleanly
	_add_box(root, Vector3(0.46, 0.016, 0.19), Vector3(0.0, 0.056, -0.765), Vector3(-8.0, 0.0, 0.0), _mat_gunmetal)
	# Armored upper brow ridge along aft coaming edge (max world y = 0.0775)
	_add_box(root, Vector3(0.41, 0.008, 0.028), Vector3(0.0, 0.0735, -0.680), Vector3(-4.0, 0.0, 0.0), _mat_alloy_dark)
	_add_box(root, Vector3(0.14, 0.004, 0.018), Vector3(0.0, 0.076, -0.684), Vector3(-4.0, 0.0, 0.0), _mat_trim_steel)
	# Recessed matte vent trough + 6 angled ventilation louver slats on the coaming deck
	_add_box(root, Vector3(0.28, 0.006, 0.105), Vector3(0.0, 0.059, -0.772), Vector3(-8.0, 0.0, 0.0), _mat_matte_well)
	for v_i in range(6):
		var vz: float = -0.728 - float(v_i) * 0.017
		var vy: float = 0.066 - float(v_i) * 0.0024
		_add_box(root, Vector3(0.268, 0.0035, 0.011), Vector3(0.0, vy, vz), Vector3(-22.0, 0.0, 0.0), _mat_trim_steel)
	# Flanking sloped wing coaming shoulders + hex-bolts
	for side: float in [-1.0, 1.0]:
		_add_box(root, Vector3(0.14, 0.016, 0.18), Vector3(side * 0.28, 0.032, -0.73), Vector3(-10.0, -side * 22.0, -side * 12.0), _mat_gunmetal)
		_add_hex_bolt(root, 0.0045, 0.005, Vector3(side * 0.175, 0.070, -0.715), Vector3(-8.0, 0.0, 0.0), _mat_trim_steel)
		_add_hex_bolt(root, 0.0045, 0.005, Vector3(side * 0.175, 0.056, -0.820), Vector3(-8.0, 0.0, 0.0), _mat_trim_steel)

	# --- Lower Center Pedestal, Tactile Toggle Bank & Illuminated Power-Distribution Bar ---
	_add_box(root, Vector3(0.37, 0.21, 0.19), Vector3(0.0, -0.235, -0.68), Vector3(-18.0, 0.0, 0.0), _mat_gunmetal)
	_add_box(root, Vector3(0.33, 0.088, 0.016), Vector3(0.0, -0.172, -0.592), Vector3(-22.0, 0.0, 0.0), _mat_alloy_dark)
	_add_box(root, Vector3(0.31, 0.018, 0.008), Vector3(0.0, -0.140, -0.602), Vector3(-22.0, 0.0, 0.0), _mat_matte_well)

	# Illuminated 3-channel Imperial Power-Distribution status bar (WEP / ENG / CLK)
	var pwr_mats: Array[StandardMaterial3D] = [_mat_power_wep, _mat_power_eng, _mat_power_clk]
	for ch in range(3):
		var ch_x: float = -0.095 + float(ch) * 0.095
		for seg in range(4):
			var sx: float = ch_x - 0.024 + float(seg) * 0.016
			_add_box(root, Vector3(0.012, 0.007, 0.005), Vector3(sx, -0.140, -0.597), Vector3(-22.0, 0.0, 0.0), pwr_mats[ch])

	# 6 Center pedestal metallic flip-guard toggle switches
	for i in range(6):
		var sx: float = -0.115 + float(i) * 0.046
		var is_guarded: bool = (i == 0 or i == 5)
		_add_toggle_switch(root, Vector3(sx, -0.176, -0.584), Vector3(-22.0, 0.0, 0.0), is_guarded)

	# Dash cheek switch sub-panels (angled cheeks bridging center pedestal & side MFDs)
	for side: float in [-1.0, 1.0]:
		var cheek := Node3D.new()
		cheek.name = "PortDashCheek" if side < 0.0 else "StarboardDashCheek"
		cheek.position = Vector3(side * 0.245, -0.190, -0.575)
		cheek.rotation_degrees = Vector3(-18.0, -side * 24.0, 0.0)
		root.add_child(cheek)

		_add_box(cheek, Vector3(0.115, 0.092, 0.022), Vector3.ZERO, Vector3.ZERO, _mat_alloy_dark)
		_add_box(cheek, Vector3(0.098, 0.068, 0.008), Vector3(0.0, 0.0, 0.010), Vector3.ZERO, _mat_matte_well)
		# 2x3 Star Wars studio miniature backlit rocker grid
		for r in range(2):
			for c in range(3):
				var bx: float = -0.030 + float(c) * 0.030
				var by: float = 0.016 - float(r) * 0.030
				var bmat: StandardMaterial3D = _pick_console_pip(side, r + 2, c)
				_add_box(cheek, Vector3(0.022, 0.018, 0.006), Vector3(bx, by, 0.013), Vector3.ZERO, _mat_gunmetal)
				_add_box(cheek, Vector3(0.016, 0.011, 0.005), Vector3(bx, by, 0.016), Vector3.ZERO, bmat)

	# --- 2. Left & Right Angled MFD Housings with Deep Glare-Shield Hoods ---
	for side: float in [-1.0, 1.0]:
		var mfd_frame := Node3D.new()
		mfd_frame.name = "LeftMFDBezel" if side < 0.0 else "RightMFDBezel"
		mfd_frame.position = Vector3(side * CockpitDisplays.SIDE_MFD_POS_X, CockpitDisplays.SIDE_MFD_POS_Y, CockpitDisplays.SIDE_MFD_POS_Z)
		mfd_frame.rotation_degrees = Vector3(CockpitDisplays.SIDE_MFD_ROT_X, -side * CockpitDisplays.SIDE_MFD_ROT_Y, 0.0)
		root.add_child(mfd_frame)

		# Screen is 0.28 x 0.185 (half-extents 0.14 x 0.0925)
		_add_box(mfd_frame, Vector3(0.324, 0.224, 0.034), Vector3(0.0, 0.0, -0.020), Vector3.ZERO, _mat_alloy_dark)
		_add_box(mfd_frame, Vector3(0.292, 0.194, 0.008), Vector3(0.0, 0.0, -0.005), Vector3.ZERO, _mat_matte_well)

		# Chamfered 4-sided inner bezel
		_add_box(mfd_frame, Vector3(0.326, 0.014, 0.022), Vector3(0.0, 0.103, -0.001), Vector3.ZERO, _mat_gunmetal)
		_add_box(mfd_frame, Vector3(0.326, 0.018, 0.024), Vector3(0.0, -0.104, 0.001), Vector3.ZERO, _mat_gunmetal)
		_add_box(mfd_frame, Vector3(0.016, 0.202, 0.022), Vector3(-0.153, 0.0, -0.001), Vector3.ZERO, _mat_gunmetal)
		_add_box(mfd_frame, Vector3(0.016, 0.202, 0.022), Vector3(0.153, 0.0, -0.001), Vector3.ZERO, _mat_gunmetal)

		# Deep 3-sided recessed glare-shield hood (angled slightly up in local X to clear eye ray!)
		_add_box(mfd_frame, Vector3(0.334, 0.010, 0.044), Vector3(0.0, 0.112, 0.017), Vector3(-12.0, 0.0, 0.0), _mat_gunmetal)
		_add_box(mfd_frame, Vector3(0.316, 0.004, 0.036), Vector3(0.0, 0.107, 0.016), Vector3(-12.0, 0.0, 0.0), _mat_matte_well)
		_add_box(mfd_frame, Vector3(0.010, 0.210, 0.042), Vector3(-0.162, 0.002, 0.015), Vector3.ZERO, _mat_alloy_dark)
		_add_box(mfd_frame, Vector3(0.010, 0.210, 0.042), Vector3(0.162, 0.002, 0.015), Vector3.ZERO, _mat_alloy_dark)
		# Brushed steel hood trim lip & 4 corner hex-bolts
		_add_box(mfd_frame, Vector3(0.336, 0.005, 0.007), Vector3(0.0, 0.117, 0.037), Vector3(-12.0, 0.0, 0.0), _mat_trim_steel)
		for bx: float in [-0.152, 0.152]:
			_add_hex_bolt(mfd_frame, 0.0038, 0.005, Vector3(bx, 0.101, 0.011), Vector3(90.0, 0.0, 0.0), _mat_trim_steel)
			_add_hex_bolt(mfd_frame, 0.0038, 0.005, Vector3(bx, -0.104, 0.013), Vector3(90.0, 0.0, 0.0), _mat_trim_steel)

		# Lower bezel recessed tray + 5 crisp backlit softkeys
		_add_box(mfd_frame, Vector3(0.228, 0.012, 0.007), Vector3(0.0, -0.104, 0.011), Vector3.ZERO, _mat_matte_well)
		for k in range(5):
			var kx: float = -0.084 + float(k) * 0.042
			var k_mat: StandardMaterial3D = _mat_pip_amber if side < 0.0 else _mat_pip_cyan
			if k == 0 or k == 4:
				k_mat = _mat_pip_white
			_add_box(mfd_frame, Vector3(0.022, 0.009, 0.005), Vector3(kx, -0.104, 0.013), Vector3.ZERO, _mat_alloy_dark)
			_add_box(mfd_frame, Vector3(0.016, 0.0055, 0.004), Vector3(kx, -0.104, 0.015), Vector3.ZERO, k_mat)

	# --- 3. Left & Right Armored Lower Side Consoles with Iconic Star Wars Switch Banks ---
	for side: float in [-1.0, 1.0]:
		var console := Node3D.new()
		console.name = "PortSideConsole" if side < 0.0 else "StarboardSideConsole"
		console.position = Vector3(side * 0.55, -0.27, -0.34)
		console.rotation_degrees = Vector3(0.0, -side * 12.0, side * 18.0)
		root.add_child(console)

		# Main angled console hull, stepped deck plate, brushed chamfer rail & bolts
		_add_box(console, Vector3(0.29, 0.16, 0.65), Vector3(0.0, -0.06, 0.0), Vector3.ZERO, _mat_gunmetal)
		_add_box(console, Vector3(0.245, 0.016, 0.59), Vector3(-side * 0.01, 0.022, 0.0), Vector3.ZERO, _mat_alloy_dark)
		_add_box(console, Vector3(0.018, 0.024, 0.63), Vector3(-side * 0.138, 0.026, 0.0), Vector3.ZERO, _mat_trim_steel)
		_add_box(console, Vector3(0.014, 0.020, 0.61), Vector3(side * 0.128, 0.024, 0.0), Vector3.ZERO, _mat_gunmetal)

		# Classic Star Wars recessed translucent rocker-switch grid (forward bay reserved for Throttle / Gear)
		var z_start: float = 0.035
		var rows: int = 4
		var tray_len: float = float(rows) * 0.056 + 0.024
		var tray_center_z: float = z_start + float(rows - 1) * 0.028
		_add_box(console, Vector3(0.164, 0.008, tray_len), Vector3(-0.005, 0.029, tray_center_z), Vector3.ZERO, _mat_matte_well)

		for r in range(rows):
			var pz: float = z_start + float(r) * 0.056
			for col_i in range(3):
				var px: float = -0.056 + float(col_i) * 0.051
				var pip_mat: StandardMaterial3D = _pick_console_pip(side, r, col_i)
				# Small dark switch housing + glowing translucent rectangular keycap
				_add_box(console, Vector3(0.031, 0.006, 0.022), Vector3(px, 0.032, pz), Vector3.ZERO, _mat_gunmetal)
				_add_box(console, Vector3(0.024, 0.0055, 0.015), Vector3(px, 0.0355, pz), Vector3.ZERO, pip_mat)

		# Starboard aft illuminated mini diagnostic bar bank
		if side > 0.0:
			_add_box(console, Vector3(0.164, 0.008, 0.068), Vector3(-0.005, 0.029, 0.195), Vector3.ZERO, _mat_matte_well)
			for b_i in range(6):
				var bz: float = 0.172 + float(b_i) * 0.009
				var b_mat: StandardMaterial3D = _mat_pip_cyan if b_i < 2 else (_mat_pip_amber if b_i < 5 else _mat_pip_red)
				var bw: float = 0.12 - float(b_i % 3) * 0.024
				_add_box(console, Vector3(bw, 0.004, 0.0045), Vector3(-0.065 + bw * 0.5, 0.034, bz), Vector3.ZERO, b_mat)

		# Metallic flip-guard toggle switches along outer console ridge
		for sw in range(4):
			var sw_z: float = -0.17 + float(sw) * 0.105
			var guarded: bool = (sw == 0 or sw == 3)
			_add_toggle_switch(console, Vector3(side * 0.092, 0.031, sw_z), Vector3(-90.0, 0.0, -side * 16.0), guarded)

		# Console corner hex-bolts
		for bz: float in [-0.275, 0.275]:
			_add_hex_bolt(console, 0.005, 0.005, Vector3(-side * 0.115, 0.032, bz), Vector3.ZERO, _mat_trim_steel)
			_add_hex_bolt(console, 0.005, 0.005, Vector3(side * 0.105, 0.032, bz), Vector3.ZERO, _mat_trim_steel)

	# --- 4. Braided Dark Power Conduits / Cables Curving Neatly Under Dash into Side Consoles ---
	for side: float in [-1.0, 1.0]:
		# Upper power bundle from center pedestal underside out to side console forward bay
		_add_cable_curve(
			root,
			Vector3(side * 0.15, -0.22, -0.64),
			Vector3(side * 0.30, -0.27, -0.58),
			Vector3(side * 0.44, -0.26, -0.50),
			0.011,
			8,
			_mat_cable_braid
		)
		# Lower secondary cooling conduit
		_add_cable_curve(
			root,
			Vector3(side * 0.14, -0.27, -0.62),
			Vector3(side * 0.29, -0.34, -0.54),
			Vector3(side * 0.46, -0.32, -0.44),
			0.0085,
			8,
			_mat_cable_braid
		)
		# Metallic cable retention clamps
		_add_cylinder(root, 0.0145, 0.0145, 0.014, Vector3(side * 0.30, -0.268, -0.578), Vector3(0.0, side * 25.0, 82.0), _mat_trim_steel)
		_add_cylinder(root, 0.012, 0.012, 0.012, Vector3(side * 0.29, -0.335, -0.538), Vector3(0.0, side * 25.0, 82.0), _mat_trim_steel)

	# Dedicated Stygium power feed conduit from center pedestal to Stygium core plinth
	_add_cable_curve(
		root,
		Vector3(-0.16, -0.24, -0.59),
		Vector3(-0.27, -0.29, -0.53),
		Vector3(-0.365, -0.245, -0.455),
		0.0095,
		8,
		_mat_cable_braid
	)

	# Cockpit lower floor & side footwell plates (encloses lower interior)
	_add_box(root, Vector3(0.92, 0.03, 0.90), Vector3(0.0, -0.52, -0.40), Vector3.ZERO, _mat_alloy_dark)
	# Floor deck traction ribs
	for rib in range(5):
		var rz: float = -0.72 + float(rib) * 0.14
		_add_box(root, Vector3(0.76, 0.008, 0.022), Vector3(0.0, -0.502, rz), Vector3.ZERO, _mat_gunmetal)
	_add_box(root, Vector3(0.04, 0.28, 0.85), Vector3(-0.68, -0.38, -0.38), Vector3.ZERO, _mat_gunmetal)
	_add_box(root, Vector3(0.04, 0.28, 0.85), Vector3(0.68, -0.38, -0.38), Vector3.ZERO, _mat_gunmetal)


# ==============================================================================
# SLIM ARMORED OVERHEAD CANOPY STATUS BROW (ALL y >= 0.50)
# ==============================================================================
func _build_overhead_status_brow() -> void:
	## Sleek dark brushed-durasteel armored brow housing around the 4th Overhead Tactical
	## Annunciator Display at Vector3(0.0, 0.56, -0.78), keeping all geometry at world y >= 0.50
	## so the octagonal front glass and forward-swept wingtips remain 100% unobstructed.
	var brow := Node3D.new()
	brow.name = "OverheadStatusBrow"
	brow.position = CockpitDisplays.OVERHEAD_MFD_POS
	brow.rotation_degrees = CockpitDisplays.OVERHEAD_MFD_ROT
	add_child(brow)

	# Screen quad is 0.46 x 0.10 (half-extents 0.23 x 0.05)
	# Compact armored backing housing & recessed dark matte surround
	_add_box(brow, Vector3(0.500, 0.120, 0.028), Vector3(0.0, 0.002, -0.017), Vector3.ZERO, _mat_alloy_dark)
	_add_box(brow, Vector3(0.472, 0.106, 0.006), Vector3(0.0, 0.0, -0.004), Vector3.ZERO, _mat_matte_well)

	# Slim 4-bar chamfered brushed-durasteel bezel (bottom lip stays strictly world y >= 0.503)
	_add_box(brow, Vector3(0.506, 0.011, 0.020), Vector3(0.0, 0.056, 0.001), Vector3.ZERO, _mat_gunmetal)
	_add_box(brow, Vector3(0.506, 0.0075, 0.018), Vector3(0.0, -0.054, 0.001), Vector3.ZERO, _mat_gunmetal)
	_add_box(brow, Vector3(0.016, 0.114, 0.022), Vector3(-0.243, 0.001, 0.002), Vector3.ZERO, _mat_gunmetal)
	_add_box(brow, Vector3(0.016, 0.114, 0.022), Vector3(0.243, 0.001, 0.002), Vector3.ZERO, _mat_gunmetal)

	# Upper recessed glare visor lip + brushed steel center crest trim
	_add_box(brow, Vector3(0.512, 0.007, 0.030), Vector3(0.0, 0.062, 0.012), Vector3(8.0, 0.0, 0.0), _mat_alloy_dark)
	_add_box(brow, Vector3(0.180, 0.004, 0.006), Vector3(0.0, 0.064, 0.025), Vector3.ZERO, _mat_trim_steel)

	# Side cheek hex bolts + live Gear / Hatch micro-annunciator LED strips on brow flanks
	for side: float in [-1.0, 1.0]:
		_add_hex_bolt(brow, 0.0034, 0.005, Vector3(side * 0.243, 0.048, 0.013), Vector3(90.0, 0.0, 0.0), _mat_trim_steel)
		_add_hex_bolt(brow, 0.0034, 0.005, Vector3(side * 0.243, -0.046, 0.013), Vector3(90.0, 0.0, 0.0), _mat_trim_steel)
		var cheek_led_mat: StandardMaterial3D = _mat_gear_led if side < 0.0 else _mat_hatch_led
		_add_box(brow, Vector3(0.005, 0.042, 0.005), Vector3(side * 0.244, 0.001, 0.013), Vector3.ZERO, cheek_led_mat)

	# Twin sleek upper canopy mounting brackets anchoring brow cleanly into overhead arch (world y >= 0.56)
	for side: float in [-1.0, 1.0]:
		var b_start := Vector3(side * 0.235, 0.605, -0.785)
		var b_end := Vector3(side * 0.345, 0.675, -0.960)
		_add_strut_between(self, b_start, b_end, 0.016, _mat_alloy_dark)
		_add_box(self, Vector3(0.028, 0.014, 0.024), b_start, Vector3(24.0, 0.0, 0.0), _mat_trim_steel)


# ==============================================================================
# PRECISION INTERIOR CANOPY FRAMING & OCTAGONAL STRUT DETAIL
# ==============================================================================
func _build_window_strut_trim() -> void:
	## Hugs the exact outer octagonal rim of the GLB front window at z = -1.25 (r = 0.742)
	## leaving 100% of the glass panes completely unobstructed.
	var trim_root := Node3D.new()
	trim_root.name = "WindowStrutTrim"
	add_child(trim_root)

	var ring_z: float = -1.25
	var oct_r: float = 0.742
	var seg_len: float = 2.0 * oct_r * sin(PI / 8.0) + 0.018

	for i in range(8):
		var mid_ang: float = (float(i) + 0.5) * (TAU / 8.0)
		var rot_z_deg: float = rad_to_deg(mid_ang + PI * 0.5)
		var radial := Vector3(cos(mid_ang), sin(mid_ang), 0.0)

		# Primary armored octagonal frame strut
		var main_pos := radial * oct_r + Vector3(0.0, 0.0, ring_z)
		_add_box(trim_root, Vector3(seg_len, 0.028, 0.036), main_pos, Vector3(0.0, 0.0, rot_z_deg), _mat_alloy_dark)

		# Stepped outer chamfer flange
		var outer_pos := radial * (oct_r + 0.016) + Vector3(0.0, 0.0, ring_z + 0.006)
		_add_box(trim_root, Vector3(seg_len * 0.96, 0.012, 0.024), outer_pos, Vector3(0.0, 0.0, rot_z_deg), _mat_gunmetal)

		# Subtle etched pressure-seal inner steel ribbing (hugs inner lip without entering glass)
		var seal_pos := radial * (oct_r - 0.013) + Vector3(0.0, 0.0, ring_z + 0.010)
		_add_box(trim_root, Vector3(seg_len * 0.92, 0.0055, 0.014), seal_pos, Vector3(0.0, 0.0, rot_z_deg), _mat_trim_steel)

		# 3 etched seal-rib notches spaced cleanly along each strut face
		for n_i in range(-1, 2):
			var tang := Vector3(-sin(mid_ang), cos(mid_ang), 0.0)
			var notch_pos := radial * (oct_r - 0.005) + tang * (float(n_i) * 0.14) + Vector3(0.0, 0.0, ring_z + 0.019)
			_add_box(trim_root, Vector3(0.012, 0.016, 0.004), notch_pos, Vector3(0.0, 0.0, rot_z_deg), _mat_matte_well)

		# Multi-part chamfered armored corner clamp at each octagonal vertex
		var vert_ang: float = float(i) * (TAU / 8.0)
		var v_rot_deg: float = rad_to_deg(vert_ang + PI * 0.5)
		var v_rad := Vector3(cos(vert_ang), sin(vert_ang), 0.0)
		var v_tang := Vector3(-sin(vert_ang), cos(vert_ang), 0.0)

		var clamp_pos := v_rad * (oct_r + 0.004) + Vector3(0.0, 0.0, ring_z + 0.012)
		_add_box(trim_root, Vector3(0.068, 0.036, 0.022), clamp_pos, Vector3(0.0, 0.0, v_rot_deg), _mat_gunmetal)
		_add_box(trim_root, Vector3(0.052, 0.022, 0.008), clamp_pos + Vector3(0.0, 0.0, 0.012), Vector3(0.0, 0.0, v_rot_deg), _mat_trim_steel)

		# Dual micro-rivets on each corner clamp
		for r_side: float in [-1.0, 1.0]:
			var riv_pos := clamp_pos + v_tang * (r_side * 0.020) + Vector3(0.0, 0.0, 0.015)
			_add_hex_bolt(trim_root, 0.0038, 0.005, riv_pos, Vector3(90.0, 0.0, v_rot_deg), _mat_alloy_dark)

		# Tiny green/amber canopy-seal pressure status LED hugging the outer clamp rim
		var led_pos := v_rad * (oct_r - 0.008) + Vector3(0.0, 0.0, ring_z + 0.022)
		var led_mat: StandardMaterial3D = _mat_pip_green if (i % 2 == 0) else _mat_pip_amber
		_add_box(trim_root, Vector3(0.015, 0.005, 0.005), led_pos, Vector3(0.0, 0.0, v_rot_deg), led_mat)

	# Lower diagonal armored knee-ribs from dash corners to lower octagonal frame (all y <= 0.02)
	for side: float in [-1.0, 1.0]:
		var start_p := Vector3(side * 0.48, -0.06, -0.66)
		var end_p := Vector3(side * 0.54, -0.34, -1.24)
		_add_strut_between(trim_root, start_p, end_p, 0.020, _mat_gunmetal)
		# Steel reinforcement sleeve mid-strut + bolted end flanges
		var mid_p: Vector3 = start_p.lerp(end_p, 0.50)
		var sleeve_a: Vector3 = start_p.lerp(end_p, 0.36)
		var sleeve_b: Vector3 = start_p.lerp(end_p, 0.64)
		_add_strut_between(trim_root, sleeve_a, sleeve_b, 0.025, _mat_alloy_dark)
		_add_box(trim_root, Vector3(0.036, 0.036, 0.016), start_p, Vector3(0.0, -side * 15.0, 0.0), _mat_trim_steel)
		_add_box(trim_root, Vector3(0.032, 0.032, 0.014), mid_p, Vector3(0.0, -side * 10.0, 0.0), _mat_trim_steel)


# ==============================================================================
# SCULPTED MULTI-PART TIE TWIN-GRIP FLIGHT YOKE
# ==============================================================================
func _build_control_yoke() -> void:
	_yoke_pivot = Node3D.new()
	_yoke_pivot.name = "ControlYokePivot"
	_yoke_pivot.position = YOKE_PIVOT_POS
	add_child(_yoke_pivot)

	# Anchored floor mounting plate + 6 hex bolts + ribbed hydraulic column bellows boot
	_add_cylinder(self, 0.076, 0.082, 0.016, YOKE_PIVOT_POS + Vector3(0.0, -0.115, 0.0), Vector3.ZERO, _mat_alloy_dark)
	for b_i in range(6):
		var ba: float = float(b_i) * (TAU / 6.0)
		_add_hex_bolt(self, 0.0045, 0.006, YOKE_PIVOT_POS + Vector3(cos(ba) * 0.066, -0.105, sin(ba) * 0.066), Vector3.ZERO, _mat_trim_steel)

	# 5 Stacked ribbed rubber hydraulic boot bellows rings
	for ring_i in range(5):
		var ry: float = -0.098 + float(ring_i) * 0.016
		var r_base: float = lerpf(0.064, 0.044, float(ring_i) / 4.0)
		_add_cylinder(self, r_base * 0.88, r_base, 0.010, YOKE_PIVOT_POS + Vector3(0.0, ry, 0.0), Vector3.ZERO, _mat_rubber_grip)
		_add_cylinder(self, r_base, r_base * 0.88, 0.007, YOKE_PIVOT_POS + Vector3(0.0, ry + 0.008, 0.0), Vector3.ZERO, _mat_rubber_grip)

	# Machined hydraulic collar ring at boot top
	_add_cylinder(self, 0.046, 0.048, 0.018, YOKE_PIVOT_POS + Vector3(0.0, -0.020, 0.0), Vector3.ZERO, _mat_trim_steel)

	_yoke_recoil = Node3D.new()
	_yoke_recoil.name = "YokeRecoil"
	_yoke_pivot.add_child(_yoke_recoil)

	# Central articulated steering column + twin chrome hydraulic damper rods
	_add_cylinder(_yoke_recoil, 0.025, 0.032, 0.145, Vector3(0.0, -0.005, 0.0), Vector3(-10.0, 0.0, 0.0), _mat_gunmetal)
	for side: float in [-1.0, 1.0]:
		_add_cylinder(_yoke_recoil, 0.0055, 0.0055, 0.095, Vector3(side * 0.026, 0.008, 0.008), Vector3(-10.0, 0.0, -side * 6.0), _mat_trim_steel)

	# Machined central TIE yoke diagnostic hub
	var hub := Node3D.new()
	hub.position = Vector3(0.0, 0.070, -0.010)
	hub.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	_yoke_recoil.add_child(hub)

	_add_box(hub, Vector3(0.104, 0.070, 0.052), Vector3.ZERO, Vector3.ZERO, _mat_alloy_dark)
	_add_box(hub, Vector3(0.092, 0.056, 0.012), Vector3(0.0, 0.0, 0.024), Vector3.ZERO, _mat_gunmetal)
	_add_box(hub, Vector3(0.076, 0.040, 0.008), Vector3(0.0, 0.0, 0.028), Vector3.ZERO, _mat_matte_well)
	# Corner hub micro-bolts
	for hx: float in [-0.040, 0.040]:
		for hy: float in [-0.022, 0.022]:
			_add_hex_bolt(hub, 0.0032, 0.004, Vector3(hx, hy, 0.031), Vector3(90.0, 0.0, 0.0), _mat_trim_steel)

	# Recessed glowing weapon-ready & lock telemetry bars on hub faceplate
	_add_box(hub, Vector3(0.062, 0.006, 0.005), Vector3(0.0, 0.011, 0.032), Vector3.ZERO, _mat_yoke_wep_led)
	_add_box(hub, Vector3(0.018, 0.008, 0.005), Vector3(-0.023, -0.003, 0.032), Vector3.ZERO, _mat_pip_cyan)
	_add_box(hub, Vector3(0.020, 0.010, 0.005), Vector3(0.0, -0.003, 0.032), Vector3.ZERO, _mat_yoke_lock_led)
	_add_box(hub, Vector3(0.018, 0.008, 0.005), Vector3(0.023, -0.003, 0.032), Vector3.ZERO, _mat_pip_amber)
	_add_box(hub, Vector3(0.052, 0.0045, 0.005), Vector3(0.0, -0.014, 0.032), Vector3.ZERO, _mat_pip_white)

	# Sculpted crossbar arms + ergonomic twin grips
	for side: float in [-1.0, 1.0]:
		# Primary structural crossbar + upper reinforcement rib
		_add_box(_yoke_recoil, Vector3(0.098, 0.022, 0.026), Vector3(side * 0.086, 0.052, -0.006), Vector3(0.0, -side * 12.0, -side * 12.0), _mat_gunmetal)
		_add_box(_yoke_recoil, Vector3(0.072, 0.009, 0.012), Vector3(side * 0.082, 0.066, -0.008), Vector3(0.0, -side * 12.0, -side * 16.0), _mat_trim_steel)

		# Contoured ergonomic TIE twin grip assembly
		var grip := Node3D.new()
		grip.position = Vector3(side * 0.136, 0.088, 0.012)
		grip.rotation_degrees = Vector3(-10.0, -side * 14.0, side * 8.0)
		_yoke_recoil.add_child(grip)

		# Tapered core grip shaft
		_add_cylinder(grip, 0.0145, 0.0175, 0.126, Vector3.ZERO, Vector3.ZERO, _mat_rubber_grip)
		# 5 Segmented knurled ergonomic grip rings
		for gr in range(5):
			var gy: float = -0.044 + float(gr) * 0.021
			var gr_r: float = 0.0188 - absf(float(gr) - 2.0) * 0.0008
			_add_cylinder(grip, gr_r, gr_r * 0.96, 0.014, Vector3(0.0, gy, 0.0), Vector3.ZERO, _mat_rubber_grip)
		# Machined steel lower pommel cap & upper collar
		_add_cylinder(grip, 0.0195, 0.0180, 0.015, Vector3(0.0, -0.060, 0.0), Vector3.ZERO, _mat_trim_steel)
		_add_cylinder(grip, 0.0185, 0.0175, 0.010, Vector3(0.0, 0.046, 0.0), Vector3.ZERO, _mat_trim_steel)

		# Sculpted crimson index-finger trigger guard (curved forward cage + trigger blade)
		_add_box(grip, Vector3(0.006, 0.006, 0.024), Vector3(0.0, 0.042, -0.022), Vector3(12.0, 0.0, 0.0), _mat_guard_crimson)
		_add_box(grip, Vector3(0.006, 0.044, 0.006), Vector3(0.0, 0.022, -0.032), Vector3.ZERO, _mat_guard_crimson)
		_add_box(grip, Vector3(0.006, 0.006, 0.024), Vector3(0.0, 0.002, -0.022), Vector3(-12.0, 0.0, 0.0), _mat_guard_crimson)
		# Dual-stage crimson laser trigger blade inside guard
		_add_box(grip, Vector3(0.008, 0.022, 0.007), Vector3(0.0, 0.026, -0.020), Vector3(18.0, 0.0, 0.0), _mat_trigger_red)

		# Upper contoured thumb-control head housing
		_add_box(grip, Vector3(0.038, 0.036, 0.044), Vector3(0.0, 0.068, -0.004), Vector3(-12.0, 0.0, 0.0), _mat_alloy_dark)
		_add_box(grip, Vector3(0.030, 0.007, 0.034), Vector3(0.0, 0.087, -0.008), Vector3(-12.0, 0.0, 0.0), _mat_trim_steel)

		# Glowing crimson thumb weapon-release trigger button
		_add_cylinder(grip, 0.0095, 0.010, 0.007, Vector3(-side * 0.007, 0.072, 0.016), Vector3(78.0, 0.0, 0.0), _mat_alloy_dark)
		_add_cylinder(grip, 0.0075, 0.0075, 0.010, Vector3(-side * 0.007, 0.072, 0.018), Vector3(78.0, 0.0, 0.0), _mat_trigger_red)

		# Metallic 4-way thumb hat-switch on opposite upper quadrant
		var hat_pos := Vector3(side * 0.010, 0.064, 0.016)
		_add_cylinder(grip, 0.0042, 0.0052, 0.010, hat_pos, Vector3(78.0, 0.0, 0.0), _mat_trim_steel)
		_add_cylinder(grip, 0.0085, 0.0065, 0.0055, hat_pos + Vector3(0.0, 0.001, 0.006), Vector3(78.0, 0.0, 0.0), _mat_trim_steel, 8)
		_add_box(grip, Vector3(0.005, 0.005, 0.003), hat_pos + Vector3(0.0, 0.0015, 0.009), Vector3(-12.0, 0.0, 0.0), _mat_pip_amber)


# ==============================================================================
# HIGH-DETAIL LEFT THROTTLE QUADRANT & STYGIUM CRYSTAL CONTAINMENT REACTOR
# ==============================================================================
func _build_throttle_and_stygium_core() -> void:
	var quad_root := Node3D.new()
	quad_root.name = "ThrottleAndStygiumCore"
	quad_root.position = THROTTLE_BASE_POS
	add_child(quad_root)

	# --- 1. Machined Recessed Left Throttle Quadrant ---
	_add_box(quad_root, Vector3(0.088, 0.042, 0.236), Vector3(0.0, -0.012, 0.0), Vector3.ZERO, _mat_alloy_dark)
	_add_box(quad_root, Vector3(0.076, 0.008, 0.222), Vector3(0.0, 0.008, 0.0), Vector3.ZERO, _mat_gunmetal)
	# Deep recessed slide channel + twin machined steel guide rails
	_add_box(quad_root, Vector3(0.024, 0.010, 0.194), Vector3(0.0, 0.009, 0.0), Vector3.ZERO, _mat_matte_well)
	_add_box(quad_root, Vector3(0.006, 0.006, 0.196), Vector3(-0.015, 0.012, 0.0), Vector3.ZERO, _mat_trim_steel)
	_add_box(quad_root, Vector3(0.006, 0.006, 0.196), Vector3(0.015, 0.012, 0.0), Vector3.ZERO, _mat_trim_steel)
	# Corner hex bolts on throttle track plate
	for tx: float in [-0.032, 0.032]:
		for tz: float in [-0.104, 0.104]:
			_add_hex_bolt(quad_root, 0.0036, 0.004, Vector3(tx, 0.013, tz), Vector3.ZERO, _mat_trim_steel)

	# Illuminated graduated throttle notches + distinct bright gold/white 50% agility sweet-spot detent!
	for i in range(7):
		var tz: float = 0.078 - float(i) * 0.026
		if i == 3:
			# 50% Agility Sweet-Spot Detent (wider bright gold/white tick on both sides of track)
			_add_box(quad_root, Vector3(0.018, 0.0045, 0.0075), Vector3(0.028, 0.013, tz), Vector3.ZERO, _mat_pip_gold)
			_add_box(quad_root, Vector3(0.014, 0.0045, 0.0075), Vector3(-0.026, 0.013, tz), Vector3.ZERO, _mat_pip_white)
		else:
			var tick_mat: StandardMaterial3D = _mat_pip_red if i >= 5 else _mat_pip_amber
			_add_box(quad_root, Vector3(0.011, 0.004, 0.0045), Vector3(0.028, 0.013, tz), Vector3.ZERO, tick_mat)

	# Sculpted Dual-Bar Sliding Throttle Handle
	_throttle_lever = Node3D.new()
	_throttle_lever.name = "ThrottleLever"
	_throttle_lever.position = Vector3(0.0, 0.014, 0.0)
	quad_root.add_child(_throttle_lever)

	# Sliding carriage block + twin machined lever arms
	_add_box(_throttle_lever, Vector3(0.024, 0.012, 0.030), Vector3(0.0, 0.004, 0.0), Vector3.ZERO, _mat_alloy_dark)
	_add_box(_throttle_lever, Vector3(0.008, 0.074, 0.018), Vector3(-0.008, 0.036, 0.0), Vector3.ZERO, _mat_trim_steel)
	_add_box(_throttle_lever, Vector3(0.008, 0.074, 0.018), Vector3(0.016, 0.036, 0.0), Vector3.ZERO, _mat_trim_steel)

	# Contoured dual-bar ergonomic throttle T-grip
	_add_cylinder(_throttle_lever, 0.0145, 0.0145, 0.098, Vector3(0.012, 0.074, 0.008), Vector3(0.0, 0.0, 90.0), _mat_rubber_grip)
	_add_cylinder(_throttle_lever, 0.0130, 0.0130, 0.098, Vector3(0.012, 0.077, -0.014), Vector3(0.0, 0.0, 90.0), _mat_gunmetal)
	_add_box(_throttle_lever, Vector3(0.096, 0.018, 0.036), Vector3(0.012, 0.075, -0.003), Vector3(-10.0, 0.0, 0.0), _mat_alloy_dark)
	# Steel end-caps & thumb boost button
	_add_cylinder(_throttle_lever, 0.0155, 0.0155, 0.008, Vector3(-0.038, 0.075, 0.004), Vector3(0.0, 0.0, 90.0), _mat_trim_steel)
	_add_cylinder(_throttle_lever, 0.0155, 0.0155, 0.008, Vector3(0.062, 0.075, 0.004), Vector3(0.0, 0.0, 90.0), _mat_trim_steel)
	_add_cylinder(_throttle_lever, 0.006, 0.006, 0.008, Vector3(0.066, 0.077, 0.003), Vector3(0.0, 0.0, 90.0), _mat_pip_amber)
	# Illuminated throttle status bar recessed into top of handle
	_add_box(_throttle_lever, Vector3(0.074, 0.006, 0.010), Vector3(0.012, 0.087, -0.002), Vector3(-10.0, 0.0, 0.0), _mat_throttle_glow)

	# --- 2. Multi-Layered Stygium Crystal Containment Reactor Core ---
	var core_mount := Node3D.new()
	core_mount.name = "StygiumCoreCage"
	core_mount.position = Vector3(0.096, 0.005, -0.048)
	quad_root.add_child(core_mount)

	# Heavy hexagonal armored reactor plinth + cooling collar + glowing base emitter lens
	_add_cylinder(core_mount, 0.040, 0.046, 0.018, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, _mat_alloy_dark, 6)
	_add_cylinder(core_mount, 0.034, 0.038, 0.009, Vector3(0.0, 0.012, 0.0), Vector3.ZERO, _mat_gunmetal, 12)
	_add_cylinder(core_mount, 0.025, 0.025, 0.006, Vector3(0.0, 0.016, 0.0), Vector3.ZERO, _mat_pip_cyan)

	# Upper magnetic-focus containment crown with 3 hex bolts
	_add_cylinder(core_mount, 0.032, 0.036, 0.013, Vector3(0.0, 0.086, 0.0), Vector3.ZERO, _mat_alloy_dark, 12)
	_add_cylinder(core_mount, 0.020, 0.026, 0.007, Vector3(0.0, 0.094, 0.0), Vector3.ZERO, _mat_trim_steel, 12)
	_add_cylinder(core_mount, 0.011, 0.011, 0.005, Vector3(0.0, 0.097, 0.0), Vector3.ZERO, _mat_pip_cyan)

	# Frosted cylindrical containment glass shroud around the crystal chamber
	var shroud := MeshInstance3D.new()
	var shroud_mesh := CylinderMesh.new()
	shroud_mesh.top_radius = 0.0315
	shroud_mesh.bottom_radius = 0.0315
	shroud_mesh.height = 0.068
	shroud_mesh.radial_segments = 24
	shroud_mesh.cap_top = false
	shroud_mesh.cap_bottom = false
	shroud.mesh = shroud_mesh
	shroud.material_override = _mat_glass_shroud
	shroud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shroud.position = Vector3(0.0, 0.049, 0.0)
	core_mount.add_child(shroud)

	# Triple metallic emitter prongs (120 deg apart) with inward energy focus claws & cyan tips
	for i in range(3):
		var a: float = float(i) * (TAU / 3.0) + PI / 6.0
		var prong := Node3D.new()
		prong.rotation.y = -a
		core_mount.add_child(prong)

		# Outer vertical armored pylon
		_add_box(prong, Vector3(0.0075, 0.074, 0.009), Vector3(0.036, 0.049, 0.0), Vector3.ZERO, _mat_trim_steel)
		# Lower & upper mounting lugs
		_add_box(prong, Vector3(0.012, 0.012, 0.012), Vector3(0.036, 0.018, 0.0), Vector3.ZERO, _mat_alloy_dark)
		_add_hex_bolt(prong, 0.0032, 0.005, Vector3(0.024, 0.094, 0.0), Vector3.ZERO, _mat_trim_steel)
		# Inward-angled emitter focus arm & glowing tip aimed at crystal equator
		_add_box(prong, Vector3(0.014, 0.006, 0.007), Vector3(0.029, 0.046, 0.0), Vector3(0.0, 0.0, 14.0), _mat_gunmetal)
		_add_box(prong, Vector3(0.005, 0.005, 0.005), Vector3(0.022, 0.045, 0.0), Vector3.ZERO, _mat_pip_cyan)

	# Counter-rotating containment gimbal rings
	var torus_a := TorusMesh.new()
	torus_a.inner_radius = 0.0245
	torus_a.outer_radius = 0.0280
	torus_a.rings = 28
	torus_a.ring_segments = 10
	_crystal_ring_a = MeshInstance3D.new()
	_crystal_ring_a.mesh = torus_a
	_crystal_ring_a.material_override = _mat_trim_steel
	_crystal_ring_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crystal_ring_a.position = Vector3(0.0, 0.046, 0.0)
	_crystal_ring_a.rotation_degrees = Vector3(38.0, 0.0, 22.0)
	core_mount.add_child(_crystal_ring_a)

	var torus_b := TorusMesh.new()
	torus_b.inner_radius = 0.0195
	torus_b.outer_radius = 0.0225
	torus_b.rings = 28
	torus_b.ring_segments = 10
	_crystal_ring_b = MeshInstance3D.new()
	_crystal_ring_b.mesh = torus_b
	_crystal_ring_b.material_override = _mat_pip_cyan
	_crystal_ring_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crystal_ring_b.position = Vector3(0.0, 0.046, 0.0)
	_crystal_ring_b.rotation_degrees = Vector3(-42.0, 90.0, -18.0)
	core_mount.add_child(_crystal_ring_b)

	# Sharp Faceted Double-Terminated Hexagonal Stygium Crystal + Glowing Inner Core
	_crystal_spin = Node3D.new()
	_crystal_spin.name = "StygiumCrystal"
	_crystal_spin.position = Vector3(0.0, 0.046, 0.0)
	core_mount.add_child(_crystal_spin)

	var outer_crystal := MeshInstance3D.new()
	outer_crystal.mesh = _build_stygium_crystal_mesh(0.0145, 0.011, 0.029)
	outer_crystal.material_override = _mat_crystal_outer
	outer_crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crystal_spin.add_child(outer_crystal)

	var inner_crystal := MeshInstance3D.new()
	inner_crystal.mesh = _build_stygium_crystal_mesh(0.0072, 0.006, 0.0165)
	inner_crystal.material_override = _mat_crystal_core
	inner_crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crystal_spin.add_child(inner_crystal)


# ==============================================================================
# PHYSICAL ANIMATED LANDING GEAR ACTUATOR LEVER & VENTRAL HATCH RELEASE TOGGLE
# ==============================================================================
func _build_gear_and_hatch_controls() -> void:
	## Mounted cleanly on the forward lower-right starboard console (all geometry y <= 0.08).
	var panel := Node3D.new()
	panel.name = "GearAndHatchControls"
	panel.position = GEAR_PANEL_POS
	panel.rotation_degrees = Vector3(0.0, -18.0, 0.0)
	add_child(panel)

	# Machined armored base deck housing + 4 corner hex bolts
	_add_box(panel, Vector3(0.160, 0.036, 0.184), Vector3(0.0, -0.014, 0.0), Vector3.ZERO, _mat_alloy_dark)
	_add_box(panel, Vector3(0.148, 0.008, 0.172), Vector3(0.0, 0.005, 0.0), Vector3.ZERO, _mat_gunmetal)
	for hx: float in [-0.066, 0.066]:
		for hz: float in [-0.078, 0.078]:
			_add_hex_bolt(panel, 0.0034, 0.004, Vector3(hx, 0.010, hz), Vector3.ZERO, _mat_trim_steel)

	# --- 1. Physical Landing Gear Actuator Lever (Right side of module) ---
	var gear_x: float = 0.030
	# Recessed actuator slot + brushed steel guide rails
	_add_box(panel, Vector3(0.022, 0.010, 0.118), Vector3(gear_x, 0.007, 0.006), Vector3.ZERO, _mat_matte_well)
	_add_box(panel, Vector3(0.005, 0.006, 0.122), Vector3(gear_x - 0.013, 0.010, 0.006), Vector3.ZERO, _mat_trim_steel)
	_add_box(panel, Vector3(0.005, 0.006, 0.122), Vector3(gear_x + 0.013, 0.010, 0.006), Vector3.ZERO, _mat_trim_steel)
	# Forward (DN) & Aft (UP) detent pips alongside lever track
	_add_box(panel, Vector3(0.010, 0.004, 0.006), Vector3(gear_x + 0.024, 0.010, -0.038), Vector3.ZERO, _mat_pip_green)
	_add_box(panel, Vector3(0.008, 0.004, 0.005), Vector3(gear_x + 0.023, 0.010, 0.006), Vector3.ZERO, _mat_pip_amber)
	_add_box(panel, Vector3(0.010, 0.004, 0.006), Vector3(gear_x + 0.024, 0.010, 0.048), Vector3.ZERO, _mat_pip_white)

	# Dedicated Landing Gear Status LED Lamp at forward bezel (off -> amber transit -> emerald locked)
	_add_box(panel, Vector3(0.042, 0.012, 0.024), Vector3(gear_x, 0.011, -0.068), Vector3(-14.0, 0.0, 0.0), _mat_alloy_dark)
	_add_box(panel, Vector3(0.032, 0.006, 0.014), Vector3(gear_x, 0.016, -0.067), Vector3(-14.0, 0.0, 0.0), _mat_gear_led)

	# Pivoting Landing Gear Actuator Lever
	_gear_lever_pivot = Node3D.new()
	_gear_lever_pivot.name = "LandingGearLeverPivot"
	_gear_lever_pivot.position = Vector3(gear_x, 0.006, 0.006)
	_gear_lever_pivot.rotation_degrees = Vector3(24.0, 0.0, 0.0)
	panel.add_child(_gear_lever_pivot)

	# Heavy steel actuator stalk + flanged collar + knurled T-handle with live LED bar
	_add_cylinder(_gear_lever_pivot, 0.006, 0.0075, 0.074, Vector3(0.0, 0.036, 0.0), Vector3.ZERO, _mat_trim_steel, 12)
	_add_cylinder(_gear_lever_pivot, 0.011, 0.011, 0.010, Vector3(0.0, 0.010, 0.0), Vector3.ZERO, _mat_alloy_dark, 12)
	_add_box(_gear_lever_pivot, Vector3(0.056, 0.016, 0.020), Vector3(0.0, 0.075, 0.0), Vector3.ZERO, _mat_alloy_dark)
	_add_cylinder(_gear_lever_pivot, 0.0105, 0.0105, 0.054, Vector3(0.0, 0.076, 0.0), Vector3(0.0, 0.0, 90.0), _mat_rubber_grip, 14)
	_add_cylinder(_gear_lever_pivot, 0.0115, 0.0115, 0.006, Vector3(-0.028, 0.076, 0.0), Vector3(0.0, 0.0, 90.0), _mat_trim_steel, 12)
	_add_cylinder(_gear_lever_pivot, 0.0115, 0.0115, 0.006, Vector3(0.028, 0.076, 0.0), Vector3(0.0, 0.0, 90.0), _mat_trim_steel, 12)
	# Live color-coded gear status LED strip embedded in top of lever handle
	_add_box(_gear_lever_pivot, Vector3(0.038, 0.0045, 0.007), Vector3(0.0, 0.086, 0.0), Vector3.ZERO, _mat_gear_led)

	# --- 2. Illuminated Ventral Hatch Release Toggle (Inboard beside Gear Lever) ---
	var hatch_mount := Node3D.new()
	hatch_mount.name = "VentralHatchToggleMount"
	hatch_mount.position = Vector3(-0.040, 0.014, -0.008)
	hatch_mount.rotation_degrees = Vector3(-18.0, 8.0, 0.0)
	panel.add_child(hatch_mount)

	# Raised angled switch housing + recessed well
	_add_box(hatch_mount, Vector3(0.054, 0.018, 0.112), Vector3.ZERO, Vector3.ZERO, _mat_alloy_dark)
	_add_box(hatch_mount, Vector3(0.044, 0.006, 0.098), Vector3(0.0, 0.009, 0.0), Vector3.ZERO, _mat_matte_well)

	# Illuminated Ventral Hatch Armed/Open Lamp Bar (glows pulsing electric cyan when landed!)
	_add_box(hatch_mount, Vector3(0.036, 0.008, 0.024), Vector3(0.0, 0.012, -0.030), Vector3.ZERO, _mat_gunmetal)
	_add_box(hatch_mount, Vector3(0.030, 0.006, 0.018), Vector3(0.0, 0.016, -0.030), Vector3.ZERO, _mat_hatch_led)

	# Protective crimson safety guard cage framing the hatch toggle switch
	_add_box(hatch_mount, Vector3(0.004, 0.022, 0.034), Vector3(-0.015, 0.020, 0.016), Vector3.ZERO, _mat_guard_crimson)
	_add_box(hatch_mount, Vector3(0.004, 0.022, 0.034), Vector3(0.015, 0.020, 0.016), Vector3.ZERO, _mat_guard_crimson)
	_add_box(hatch_mount, Vector3(0.034, 0.004, 0.012), Vector3(0.0, 0.030, 0.004), Vector3.ZERO, _mat_guard_crimson)

	# Machined hex collar + animated Ventral Hatch Release Toggle blade
	_add_hex_bolt(hatch_mount, 0.0085, 0.006, Vector3(0.0, 0.012, 0.018), Vector3.ZERO, _mat_trim_steel)
	_hatch_toggle_pivot = Node3D.new()
	_hatch_toggle_pivot.name = "VentralHatchTogglePivot"
	_hatch_toggle_pivot.position = Vector3(0.0, 0.014, 0.018)
	_hatch_toggle_pivot.rotation_degrees = Vector3(22.0, 0.0, 0.0)
	hatch_mount.add_child(_hatch_toggle_pivot)

	_add_cylinder(_hatch_toggle_pivot, 0.0036, 0.0044, 0.028, Vector3(0.0, 0.014, 0.0), Vector3.ZERO, _mat_trim_steel, 10)
	_add_box(_hatch_toggle_pivot, Vector3(0.014, 0.009, 0.009), Vector3(0.0, 0.029, 0.0), Vector3.ZERO, _mat_hatch_led)


# ==============================================================================
# REFINED PROJECTED HOLOGRAPHIC OPTICAL COMBINER GUNSIGHT
# ==============================================================================
func _build_holographic_gunsight() -> void:
	## Razor-thin projected additive Imperial combiner reticle floating inside the front glass.
	_holo_root = Node3D.new()
	_holo_root.name = "HolographicGunsight"
	_holo_root.position = HOLO_BASE_POS
	add_child(_holo_root)

	# Razor-thin outer segmented Imperial targeting ring (4 quadrants)
	var outer_ring := MeshInstance3D.new()
	outer_ring.mesh = _build_segmented_ring_mesh(0.0735, 0.0758, 4, 0.36)
	outer_ring.material_override = _mat_holo_main
	outer_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holo_root.add_child(outer_ring)

	# Razor-thin inner precision boresight ring
	var inner_ring := MeshInstance3D.new()
	inner_ring.mesh = _build_segmented_ring_mesh(0.0235, 0.0252, 4, 0.22)
	inner_ring.material_override = _mat_holo_main
	inner_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holo_root.add_child(inner_ring)

	# Crisp micro center pip
	_add_holo_quad(_holo_root, Vector2(0.0038, 0.0038), Vector3.ZERO, 45.0, _mat_holo_main)

	# 4 Ultra-crisp Imperial cardinal hairlines
	_add_holo_quad(_holo_root, Vector2(0.0018, 0.025), Vector3(0.0, 0.050, 0.0), 0.0, _mat_holo_main)
	_add_holo_quad(_holo_root, Vector2(0.0018, 0.025), Vector3(0.0, -0.050, 0.0), 0.0, _mat_holo_main)
	_add_holo_quad(_holo_root, Vector2(0.028, 0.0018), Vector3(-0.052, 0.0, 0.0), 0.0, _mat_holo_main)
	_add_holo_quad(_holo_root, Vector2(0.028, 0.0018), Vector3(0.052, 0.0, 0.0), 0.0, _mat_holo_main)

	# Stepped optical range-bracket ticks flanking outer ring
	for side: float in [-1.0, 1.0]:
		# Primary outer range bracket vertical + top/bottom hooks
		_add_holo_quad(_holo_root, Vector2(0.0018, 0.032), Vector3(side * 0.096, 0.0, 0.0), 0.0, _mat_holo_main)
		_add_holo_quad(_holo_root, Vector2(0.008, 0.0018), Vector3(side * 0.092, 0.016, 0.0), 0.0, _mat_holo_main)
		_add_holo_quad(_holo_root, Vector2(0.008, 0.0018), Vector3(side * 0.092, -0.016, 0.0), 0.0, _mat_holo_main)
		# Inner range stadia micro-ticks
		_add_holo_quad(_holo_root, Vector2(0.0016, 0.009), Vector3(side * 0.086, 0.0, 0.0), 0.0, _mat_holo_main)
		# Subtle lower convergence wing ticks
		_add_holo_quad(_holo_root, Vector2(0.011, 0.0016), Vector3(side * 0.018, -0.086, 0.0), side * 26.0, _mat_holo_main)

	# Crisp Lock-on diamond ring (scales in & pulses when has_lock is true)
	_holo_lock_diamond = Node3D.new()
	_holo_lock_diamond.name = "HoloLockDiamond"
	_holo_lock_diamond.visible = false
	_holo_root.add_child(_holo_lock_diamond)
	var d_dist: float = 0.043
	var d_len: float = 0.058
	_add_holo_quad(_holo_lock_diamond, Vector2(d_len, 0.0024), Vector3(0.0, d_dist, 0.0), 0.0, _mat_holo_lock)
	_add_holo_quad(_holo_lock_diamond, Vector2(d_len, 0.0024), Vector3(0.0, -d_dist, 0.0), 0.0, _mat_holo_lock)
	_add_holo_quad(_holo_lock_diamond, Vector2(0.0024, d_len), Vector3(-d_dist, 0.0, 0.0), 0.0, _mat_holo_lock)
	_add_holo_quad(_holo_lock_diamond, Vector2(0.0024, d_len), Vector3(d_dist, 0.0, 0.0), 0.0, _mat_holo_lock)
	_holo_lock_diamond.rotation_degrees.z = 45.0

	# Brief hit-flash X burst
	_holo_hit_diamond = Node3D.new()
	_holo_hit_diamond.name = "HoloHitDiamond"
	_holo_hit_diamond.visible = false
	_holo_root.add_child(_holo_hit_diamond)
	_add_holo_quad(_holo_hit_diamond, Vector2(0.032, 0.0028), Vector3(0.0, 0.0, 0.001), 45.0, _mat_holo_hit)
	_add_holo_quad(_holo_hit_diamond, Vector2(0.032, 0.0028), Vector3(0.0, 0.0, 0.001), -45.0, _mat_holo_hit)


# ==============================================================================
# SUBTLE DYNAMIC COCKPIT BOUNCE LIGHTS (ALL <= 0.75)
# ==============================================================================
func _build_cockpit_lights() -> void:
	# 1. Warm Imperial red/amber instrument fill light
	_ambient_dash_light = OmniLight3D.new()
	_ambient_dash_light.name = "CockpitAmbientFillLight"
	_ambient_dash_light.position = Vector3(0.0, 0.02, -0.44)
	_ambient_dash_light.light_color = Color(1.0, 0.40, 0.20)
	_ambient_dash_light.light_energy = 0.52
	_ambient_dash_light.omni_range = 1.65
	_ambient_dash_light.omni_attenuation = 1.5
	_ambient_dash_light.shadow_enabled = false
	add_child(_ambient_dash_light)

	# 2. Dynamic emerald-green laser muzzle-flash bounce light
	_laser_flash_light = OmniLight3D.new()
	_laser_flash_light.name = "CockpitLaserFlashLight"
	_laser_flash_light.position = Vector3(0.0, 0.08, -1.08)
	_laser_flash_light.light_color = Color(0.22, 1.0, 0.36)
	_laser_flash_light.light_energy = 0.0
	_laser_flash_light.omni_range = 2.5
	_laser_flash_light.omni_attenuation = 1.35
	_laser_flash_light.shadow_enabled = false
	add_child(_laser_flash_light)

	# 3. Dynamic electric-cyan Stygium cloak bounce light
	_cloak_bounce_light = OmniLight3D.new()
	_cloak_bounce_light.name = "CockpitCloakBounceLight"
	_cloak_bounce_light.position = Vector3(-0.24, -0.06, -0.46)
	_cloak_bounce_light.light_color = Color(0.16, 0.86, 1.0)
	_cloak_bounce_light.light_energy = 0.12
	_cloak_bounce_light.omni_range = 2.2
	_cloak_bounce_light.omni_attenuation = 1.4
	_cloak_bounce_light.shadow_enabled = false
	add_child(_cloak_bounce_light)


# ==============================================================================
# PROCEDURAL MESH & GEOMETRY HELPERS
# ==============================================================================
func _build_stygium_crystal_mesh(radius: float, body_half_h: float, tip_half_h: float) -> ArrayMesh:
	## Sharp faceted double-terminated 6-sided Stygium crystal prism.
	var top := Vector3(0.0, tip_half_h, 0.0)
	var bot := Vector3(0.0, -tip_half_h, 0.0)
	var upper_ring: Array[Vector3] = []
	var lower_ring: Array[Vector3] = []
	for i in range(6):
		var a: float = float(i) * (TAU / 6.0)
		var r_mod: float = radius * (1.06 if (i % 2 == 0) else 0.92)
		upper_ring.append(Vector3(cos(a) * r_mod, body_half_h, sin(a) * r_mod))
		lower_ring.append(Vector3(cos(a) * r_mod, -body_half_h, sin(a) * r_mod))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(6):
		var j: int = (i + 1) % 6
		var u0: Vector3 = upper_ring[i]
		var u1: Vector3 = upper_ring[j]
		var l0: Vector3 = lower_ring[i]
		var l1: Vector3 = lower_ring[j]
		# Upper termination facets
		_add_outward_tri(st, top, u0, u1)
		# Prism side facets
		_add_outward_tri(st, u0, l0, l1)
		_add_outward_tri(st, u0, l1, u1)
		# Lower termination facets
		_add_outward_tri(st, bot, l1, l0)

	return st.commit()


func _add_outward_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var centroid: Vector3 = (a + b + c) / 3.0
	var cross_v: Vector3 = (b - a).cross(c - a)
	var v1: Vector3 = b
	var v2: Vector3 = c
	var normal: Vector3 = -cross_v.normalized()
	if cross_v.dot(centroid) > 0.0:
		v1 = c
		v2 = b
		normal = cross_v.normalized()
	st.set_normal(normal)
	st.add_vertex(a)
	st.set_normal(normal)
	st.add_vertex(v1)
	st.set_normal(normal)
	st.add_vertex(v2)


func _build_segmented_ring_mesh(r_in: float, r_out: float, num_arcs: int, gap_rad: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step_ang: float = TAU / float(num_arcs)
	var sub_segs: int = 12

	for arc_i in range(num_arcs):
		var a_start: float = float(arc_i) * step_ang + gap_rad * 0.5 + PI * 0.25
		var a_end: float = float(arc_i + 1) * step_ang - gap_rad * 0.5 + PI * 0.25
		for s in range(sub_segs):
			var t0: float = float(s) / float(sub_segs)
			var t1: float = float(s + 1) / float(sub_segs)
			var a0: float = lerpf(a_start, a_end, t0)
			var a1: float = lerpf(a_start, a_end, t1)

			var p0_in := Vector3(cos(a0) * r_in, sin(a0) * r_in, 0.0)
			var p0_out := Vector3(cos(a0) * r_out, sin(a0) * r_out, 0.0)
			var p1_in := Vector3(cos(a1) * r_in, sin(a1) * r_in, 0.0)
			var p1_out := Vector3(cos(a1) * r_out, sin(a1) * r_out, 0.0)

			st.set_normal(Vector3.BACK)
			st.add_vertex(p0_in)
			st.add_vertex(p0_out)
			st.add_vertex(p1_out)

			st.set_normal(Vector3.BACK)
			st.add_vertex(p0_in)
			st.add_vertex(p1_out)
			st.add_vertex(p1_in)

	return st.commit()


func _add_box(parent: Node3D, box_size: Vector3, pos: Vector3, rot_deg: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box_size
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_cylinder(
	parent: Node3D,
	top_r: float,
	bot_r: float,
	h: float,
	pos: Vector3,
	rot_deg: Vector3,
	mat: Material,
	rad_segs: int = 16
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bot_r
	mesh.height = h
	mesh.radial_segments = rad_segs
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_hex_bolt(parent: Node3D, radius: float, height: float, pos: Vector3, rot_deg: Vector3, mat: Material) -> MeshInstance3D:
	return _add_cylinder(parent, radius, radius, height, pos, rot_deg, mat, 6)


func _add_toggle_switch(parent: Node3D, pos: Vector3, rot_deg: Vector3, with_flip_guard: bool) -> void:
	var sw := Node3D.new()
	sw.position = pos
	sw.rotation_degrees = rot_deg
	parent.add_child(sw)
	# Machined hex nut collar + metallic toggle lever
	_add_hex_bolt(sw, 0.0062, 0.0045, Vector3(0.0, 0.0, 0.002), Vector3(90.0, 0.0, 0.0), _mat_trim_steel)
	_add_cylinder(sw, 0.0024, 0.0032, 0.017, Vector3(0.0, 0.003, 0.010), Vector3(72.0, 0.0, 0.0), _mat_trim_steel, 10)
	if with_flip_guard:
		# Classic crimson/steel U-shaped safety flip-guard
		_add_box(sw, Vector3(0.0026, 0.016, 0.016), Vector3(-0.0075, 0.003, 0.009), Vector3.ZERO, _mat_guard_crimson)
		_add_box(sw, Vector3(0.0026, 0.016, 0.016), Vector3(0.0075, 0.003, 0.009), Vector3.ZERO, _mat_guard_crimson)
		_add_box(sw, Vector3(0.017, 0.0032, 0.016), Vector3(0.0, 0.010, 0.009), Vector3.ZERO, _mat_guard_crimson)


func _add_cable_curve(
	parent: Node3D,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	radius: float,
	segments: int,
	mat: Material
) -> void:
	var prev: Vector3 = p0
	for i in range(1, segments + 1):
		var t: float = float(i) / float(segments)
		var inv: float = 1.0 - t
		var cur: Vector3 = (inv * inv) * p0 + (2.0 * inv * t) * p1 + (t * t) * p2
		var diff: Vector3 = cur - prev
		var seg_len: float = diff.length()
		if seg_len > 0.0005:
			var mi := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = radius
			mesh.bottom_radius = radius
			mesh.height = seg_len + radius * 0.45
			mesh.radial_segments = 10
			mi.mesh = mesh
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var dir: Vector3 = diff / seg_len
			var up_ref: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
			var basis_z: Basis = Basis.looking_at(dir, up_ref)
			# Align CylinderMesh (+Y) along local -Z forward of looking_at
			var cyl_basis: Basis = basis_z * Basis(Vector3.RIGHT, -PI * 0.5)
			mi.transform = Transform3D(cyl_basis, (prev + cur) * 0.5)
			parent.add_child(mi)
		prev = cur


func _add_strut_between(parent: Node3D, p0: Vector3, p1: Vector3, thickness: float, mat: Material) -> void:
	var diff: Vector3 = p1 - p0
	var length: float = diff.length()
	if length < 0.001:
		return
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(thickness, thickness, length)
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dir: Vector3 = diff / length
	var up_ref: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	mi.transform = Transform3D(Basis.looking_at(dir, up_ref), (p0 + p1) * 0.5)
	parent.add_child(mi)


func _add_holo_quad(parent: Node3D, quad_size: Vector2, pos: Vector3, rot_z_deg: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = quad_size
	mi.mesh = quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation_degrees = Vector3(0.0, 0.0, rot_z_deg)
	parent.add_child(mi)
	return mi


func _make_emissive_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.22
	return m


func _make_holo_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = col
	return m


func _pick_console_pip(side: float, row: int, col_i: int) -> StandardMaterial3D:
	var idx: int = row * 3 + col_i
	if side > 0.0 and (idx % 4 == 0):
		return _mat_pip_cyan
	if idx % 5 == 0:
		return _mat_pip_red
	if idx % 3 == 0:
		return _mat_pip_white
	return _mat_pip_amber


static func _norm_stat(value: float) -> float:
	if value > 1.05:
		return clampf(value / 100.0, 0.0, 1.0)
	return clampf(value, 0.0, 1.0)


static func _get_float(d: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = d.get(key, fallback)
	if v is float or v is int:
		return float(v)
	return fallback


static func _get_bool(d: Dictionary, key: String, fallback: bool) -> bool:
	var v: Variant = d.get(key, fallback)
	if v is bool:
		return v
	if v is int or v is float:
		return float(v) != 0.0
	return fallback


static func _get_vec2(d: Dictionary, key: String, fallback: Vector2) -> Vector2:
	var v: Variant = d.get(key, fallback)
	if v is Vector2:
		return v as Vector2
	return fallback
