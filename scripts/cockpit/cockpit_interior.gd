class_name CockpitInterior
extends Node3D

## Tactile 3D Imperial TIE/ph Phantom Cockpit Interior.
## Built around verified GLB cockpit coordinates so the pilot sits at
## GameConfig.COCKPIT_EYE_LOCAL = Vector3(0.0, 0.22, -0.15) looking out
## cleanly through the octagonal front glass (z = -1.373) and side canopy panes.
## All lower dash/console geometry stays strictly at y <= 0.08.

const HOLO_BASE_POS := Vector3(0.0, 0.20, -1.06)
const YOKE_PIVOT_POS := Vector3(0.0, -0.40, -0.44)
const THROTTLE_BASE_POS := Vector3(-0.46, -0.25, -0.40)

var _displays: CockpitDisplays

# Shared Imperial materials
var _mat_gunmetal: StandardMaterial3D
var _mat_alloy_dark: StandardMaterial3D
var _mat_trim_steel: StandardMaterial3D
var _mat_rubber_grip: StandardMaterial3D
var _mat_pip_red: StandardMaterial3D
var _mat_pip_amber: StandardMaterial3D
var _mat_pip_white: StandardMaterial3D
var _mat_pip_cyan: StandardMaterial3D
var _mat_trigger_red: StandardMaterial3D
var _mat_yoke_lock_led: StandardMaterial3D
var _mat_throttle_glow: StandardMaterial3D
var _mat_crystal_outer: StandardMaterial3D
var _mat_crystal_core: StandardMaterial3D
var _mat_holo_main: StandardMaterial3D
var _mat_holo_lock: StandardMaterial3D
var _mat_holo_hit: StandardMaterial3D

# Animated nodes
var _yoke_pivot: Node3D
var _yoke_recoil: Node3D
var _throttle_lever: Node3D
var _crystal_spin: Node3D
var _crystal_ring_a: MeshInstance3D
var _crystal_ring_b: MeshInstance3D
var _holo_root: Node3D
var _holo_lock_diamond: Node3D
var _holo_hit_diamond: Node3D

# Dynamic cockpit lights
var _ambient_dash_light: OmniLight3D
var _laser_flash_light: OmniLight3D
var _cloak_bounce_light: OmniLight3D

# Smoothed animation state
var _smooth_pitch: float = 0.0
var _smooth_yaw: float = 0.0
var _smooth_roll: float = 0.0
var _smooth_throttle: float = 0.5
var _smooth_aim: Vector2 = Vector2.ZERO
var _smooth_lock: float = 0.0
var _elapsed: float = 0.0


func _ready() -> void:
	name = "CockpitInterior"
	_build_materials()
	_build_displays()
	_build_dash_and_consoles()
	_build_window_strut_trim()
	_build_control_yoke()
	_build_throttle_and_stygium_core()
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
	var fire_flash: float = clampf(_get_float(state, "fire_flash", 0.0), 0.0, 1.0)
	var has_lock: bool = _get_bool(state, "has_lock", false)
	var hit_flash: float = clampf(_get_float(state, "hit_flash", 0.0), 0.0, 1.0)

	# 1. Update live 3-screen diegetic SubViewport displays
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
		_mat_trigger_red.emission_energy_multiplier = 1.6 + fire_flash * 3.8

	if _mat_yoke_lock_led != null:
		var lock_col: Color = Color(0.22, 1.0, 0.45) if has_lock else Color(0.85, 0.42, 0.12)
		_mat_yoke_lock_led.albedo_color = lock_col
		_mat_yoke_lock_led.emission = lock_col
		_mat_yoke_lock_led.emission_energy_multiplier = 2.8 if has_lock else 1.1

	# 3. Animate Left Throttle Quadrant
	var target_thr: float = 1.14 if is_boosting else throttle
	_smooth_throttle = lerpf(_smooth_throttle, target_thr, clampf(delta * 10.0, 0.0, 1.0))
	if _throttle_lever != null:
		# Slide from aft (+0.075) to forward (-0.075), plus boost detent
		_throttle_lever.position.z = lerpf(0.075, -0.075, _smooth_throttle)
		_throttle_lever.rotation_degrees.x = lerpf(16.0, -20.0, clampf(_smooth_throttle, 0.0, 1.15))

	if _mat_throttle_glow != null:
		var thr_col: Color = Color(1.0, 0.22, 0.05) if is_boosting else Color(1.0, 0.56, 0.14).lerp(Color(1.0, 0.34, 0.08), throttle)
		_mat_throttle_glow.albedo_color = thr_col
		_mat_throttle_glow.emission = thr_col
		_mat_throttle_glow.emission_energy_multiplier = (4.2 + sin(_elapsed * 22.0) * 0.5) if is_boosting else (1.4 + throttle * 1.1)

	# 4. Animate Spinning Stygium Crystal Cloak Core
	var cloak_drive: float = maxf(cloak_amount, 0.25 if cloak_active else 0.0)
	var spin_rate: float = lerpf(0.85, 11.5, cloak_drive)
	if _crystal_spin != null:
		_crystal_spin.rotate_y(delta * spin_rate)
		_crystal_spin.position.y = 0.042 + sin(_elapsed * lerpf(2.2, 12.0, cloak_drive)) * 0.004
	if _crystal_ring_a != null:
		_crystal_ring_a.rotate_z(delta * lerpf(0.55, 6.2, cloak_drive))
		_crystal_ring_a.rotate_x(delta * lerpf(0.25, 2.4, cloak_drive))
	if _crystal_ring_b != null:
		_crystal_ring_b.rotate_y(-delta * lerpf(0.70, 7.5, cloak_drive))
		_crystal_ring_b.rotate_z(-delta * lerpf(0.30, 3.0, cloak_drive))

	var pulse: float = 0.85 + 0.15 * sin(_elapsed * lerpf(2.8, 16.0, cloak_drive))
	var standby_col := Color(0.10, 0.32, 0.72)
	var active_col := Color(0.12, 0.92, 1.0)
	var crys_col: Color = standby_col.lerp(active_col, cloak_drive)
	if _mat_crystal_outer != null:
		_mat_crystal_outer.albedo_color = Color(crys_col.r, crys_col.g, crys_col.b, lerpf(0.74, 0.88, cloak_drive))
		_mat_crystal_outer.emission = crys_col
		_mat_crystal_outer.emission_energy_multiplier = lerpf(0.65 * (0.4 + 0.6 * cloak_energy), 5.6, cloak_drive) * pulse
	if _mat_crystal_core != null:
		_mat_crystal_core.emission = Color(0.35, 0.85, 1.0).lerp(Color(0.82, 1.0, 1.0), cloak_drive)
		_mat_crystal_core.emission_energy_multiplier = lerpf(1.0, 7.5, cloak_drive) * pulse
	if _mat_pip_cyan != null:
		_mat_pip_cyan.emission = crys_col
		_mat_pip_cyan.emission_energy_multiplier = lerpf(0.9, 3.6, cloak_drive)

	# 5. Animate Projected Holographic Gunsight
	_smooth_aim = _smooth_aim.lerp(Vector2(clampf(aim_ndc.x, -1.0, 1.0), clampf(aim_ndc.y, -1.0, 1.0)), clampf(delta * 16.0, 0.0, 1.0))
	_smooth_lock = lerpf(_smooth_lock, 1.0 if has_lock else 0.0, clampf(delta * 12.0, 0.0, 1.0))

	if _holo_root != null:
		_holo_root.position = HOLO_BASE_POS + Vector3(_smooth_aim.x * 0.105, -_smooth_aim.y * 0.068, 0.0)

	if _mat_holo_main != null:
		var base_reticle: Color = Color(1.0, 0.36, 0.16, 0.76).lerp(Color(0.22, 0.90, 1.0, 0.82), cloak_amount * 0.65)
		var lock_reticle := Color(0.24, 1.0, 0.44, 0.94)
		_mat_holo_main.albedo_color = base_reticle.lerp(lock_reticle, _smooth_lock)

	if _holo_lock_diamond != null:
		_holo_lock_diamond.visible = _smooth_lock > 0.03
		var lock_scale: float = lerpf(1.42, 0.92 + sin(_elapsed * 10.0) * 0.04, _smooth_lock)
		_holo_lock_diamond.scale = Vector3.ONE * lock_scale
		_holo_lock_diamond.rotation.z = sin(_elapsed * 3.5) * 0.06
	if _mat_holo_lock != null:
		var l_col: Color = Color(1.0, 0.25, 0.18, 0.95).lerp(Color(0.24, 1.0, 0.45, 0.95), 0.5 + 0.5 * sin(_elapsed * 14.0))
		l_col.a *= _smooth_lock
		_mat_holo_lock.albedo_color = l_col

	if _holo_hit_diamond != null:
		_holo_hit_diamond.visible = hit_flash > 0.02
		var hit_s: float = lerpf(1.35, 0.85, hit_flash)
		_holo_hit_diamond.scale = Vector3.ONE * hit_s
	if _mat_holo_hit != null:
		_mat_holo_hit.albedo_color = Color(1.0, 0.92, 0.32, hit_flash * 0.95)

	# 6. Dynamic Cockpit Lighting
	if _ambient_dash_light != null:
		_ambient_dash_light.light_energy = lerpf(0.58, 0.24, cloak_amount) + hit_flash * 0.45
		_ambient_dash_light.light_color = Color(1.0, 0.38, 0.18).lerp(Color(1.0, 0.16, 0.12), hit_flash * 0.7)

	if _laser_flash_light != null:
		_laser_flash_light.light_energy = fire_flash * 1.35

	if _cloak_bounce_light != null:
		var shimmer: float = 0.90 + 0.10 * sin(_elapsed * 14.0)
		_cloak_bounce_light.light_energy = (0.10 * cloak_energy + 1.15 * cloak_amount) * shimmer


# ==============================================================================
# BUILDERS
# ==============================================================================
func _build_materials() -> void:
	_mat_gunmetal = StandardMaterial3D.new()
	_mat_gunmetal.albedo_color = Color(0.085, 0.095, 0.112)
	_mat_gunmetal.metallic = 0.58
	_mat_gunmetal.roughness = 0.62

	_mat_alloy_dark = StandardMaterial3D.new()
	_mat_alloy_dark.albedo_color = Color(0.048, 0.055, 0.068)
	_mat_alloy_dark.metallic = 0.80
	_mat_alloy_dark.roughness = 0.34

	_mat_trim_steel = StandardMaterial3D.new()
	_mat_trim_steel.albedo_color = Color(0.18, 0.20, 0.24)
	_mat_trim_steel.metallic = 0.86
	_mat_trim_steel.roughness = 0.36

	_mat_rubber_grip = StandardMaterial3D.new()
	_mat_rubber_grip.albedo_color = Color(0.042, 0.045, 0.052)
	_mat_rubber_grip.metallic = 0.10
	_mat_rubber_grip.roughness = 0.88

	_mat_pip_red = _make_emissive_mat(Color(1.0, 0.16, 0.12), 2.1)
	_mat_pip_amber = _make_emissive_mat(Color(1.0, 0.62, 0.14), 1.9)
	_mat_pip_white = _make_emissive_mat(Color(0.88, 0.94, 1.0), 1.5)
	_mat_pip_cyan = _make_emissive_mat(Color(0.18, 0.86, 1.0), 1.4)
	_mat_trigger_red = _make_emissive_mat(Color(1.0, 0.14, 0.10), 1.8)
	_mat_yoke_lock_led = _make_emissive_mat(Color(0.90, 0.45, 0.14), 1.4)
	_mat_throttle_glow = _make_emissive_mat(Color(1.0, 0.54, 0.14), 1.8)

	_mat_crystal_outer = StandardMaterial3D.new()
	_mat_crystal_outer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_crystal_outer.albedo_color = Color(0.14, 0.48, 0.95, 0.78)
	_mat_crystal_outer.metallic = 0.22
	_mat_crystal_outer.roughness = 0.08
	_mat_crystal_outer.emission_enabled = true
	_mat_crystal_outer.emission = Color(0.12, 0.44, 0.92)
	_mat_crystal_outer.emission_energy_multiplier = 0.85

	_mat_crystal_core = StandardMaterial3D.new()
	_mat_crystal_core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_crystal_core.albedo_color = Color(0.65, 0.96, 1.0)
	_mat_crystal_core.emission_enabled = true
	_mat_crystal_core.emission = Color(0.45, 0.90, 1.0)
	_mat_crystal_core.emission_energy_multiplier = 1.4

	_mat_holo_main = _make_holo_mat(Color(1.0, 0.36, 0.16, 0.78))
	_mat_holo_lock = _make_holo_mat(Color(0.24, 1.0, 0.45, 0.0))
	_mat_holo_hit = _make_holo_mat(Color(1.0, 0.92, 0.32, 0.0))


func _build_displays() -> void:
	_displays = CockpitDisplays.new()
	add_child(_displays)


func _build_dash_and_consoles() -> void:
	var root := Node3D.new()
	root.name = "DashAndConsoles"
	add_child(root)

	# --- Center MFD armored bezel & glare-shield coaming (all strictly y <= 0.08) ---
	var center_bezel := Node3D.new()
	center_bezel.name = "CenterMFDBezel"
	center_bezel.position = Vector3(0.0, -0.02, -0.645)
	center_bezel.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	root.add_child(center_bezel)

	# Backing plate tucked cleanly behind the center screen
	_add_box(center_bezel, Vector3(0.372, 0.214, 0.026), Vector3(0.0, -0.002, -0.017), Vector3.ZERO, _mat_alloy_dark)
	# 4 slim chamfered bezel frame bars (screen is 0.34 x 0.20, keeping top strictly <= y = 0.08)
	_add_box(center_bezel, Vector3(0.376, 0.006, 0.016), Vector3(0.0, 0.102, -0.002), Vector3.ZERO, _mat_gunmetal)
	_add_box(center_bezel, Vector3(0.376, 0.016, 0.020), Vector3(0.0, -0.108, -0.001), Vector3.ZERO, _mat_gunmetal)
	_add_box(center_bezel, Vector3(0.016, 0.210, 0.018), Vector3(-0.178, -0.002, -0.002), Vector3.ZERO, _mat_gunmetal)
	_add_box(center_bezel, Vector3(0.016, 0.210, 0.018), Vector3(0.178, -0.002, -0.002), Vector3.ZERO, _mat_gunmetal)
	# Subtle brushed steel accent corners
	_add_box(center_bezel, Vector3(0.042, 0.005, 0.006), Vector3(-0.155, 0.102, 0.005), Vector3.ZERO, _mat_trim_steel)
	_add_box(center_bezel, Vector3(0.042, 0.005, 0.006), Vector3(0.155, 0.102, 0.005), Vector3.ZERO, _mat_trim_steel)
	# Recessed glowing indicator pips along bottom bezel lip
	var center_pips: Array[StandardMaterial3D] = [_mat_pip_red, _mat_pip_amber, _mat_pip_white, _mat_pip_cyan, _mat_pip_amber, _mat_pip_red]
	for i in range(center_pips.size()):
		var px: float = -0.10 + float(i) * 0.04
		_add_box(center_bezel, Vector3(0.016, 0.006, 0.005), Vector3(px, -0.108, 0.009), Vector3.ZERO, center_pips[i])

	# Sloped matte glare-shield coaming right behind top edge (top <= y = 0.072)
	_add_box(root, Vector3(0.42, 0.018, 0.16), Vector3(0.0, 0.062, -0.74), Vector3(8.0, 0.0, 0.0), _mat_gunmetal)
	# Lower armored center pedestal / switch bay beneath center MFD
	_add_box(root, Vector3(0.36, 0.20, 0.18), Vector3(0.0, -0.23, -0.68), Vector3(-18.0, 0.0, 0.0), _mat_gunmetal)
	_add_box(root, Vector3(0.32, 0.065, 0.014), Vector3(0.0, -0.165, -0.592), Vector3(-22.0, 0.0, 0.0), _mat_alloy_dark)
	# Center switch bay tactile toggle switches
	for i in range(6):
		var sx: float = -0.11 + float(i) * 0.044
		_add_cylinder(root, 0.004, 0.003, 0.018, Vector3(sx, -0.165, -0.582), Vector3(62.0, 0.0, 0.0), _mat_trim_steel)

	# --- Left & Right Angled MFD Housings ---
	for side in [-1.0, 1.0]:
		var mfd_frame := Node3D.new()
		mfd_frame.name = "LeftMFDBezel" if side < 0.0 else "RightMFDBezel"
		mfd_frame.position = Vector3(side * 0.37, -0.09, -0.56)
		mfd_frame.rotation_degrees = Vector3(-14.0, -side * 28.0, 0.0)
		root.add_child(mfd_frame)

		# Screen is 0.26 x 0.17
		_add_box(mfd_frame, Vector3(0.288, 0.194, 0.026), Vector3(0.0, 0.0, -0.017), Vector3.ZERO, _mat_alloy_dark)
		_add_box(mfd_frame, Vector3(0.292, 0.013, 0.018), Vector3(0.0, 0.092, -0.002), Vector3.ZERO, _mat_gunmetal)
		_add_box(mfd_frame, Vector3(0.292, 0.015, 0.020), Vector3(0.0, -0.093, -0.001), Vector3.ZERO, _mat_gunmetal)
		_add_box(mfd_frame, Vector3(0.014, 0.184, 0.018), Vector3(-0.138, 0.0, -0.002), Vector3.ZERO, _mat_gunmetal)
		_add_box(mfd_frame, Vector3(0.014, 0.184, 0.018), Vector3(0.138, 0.0, -0.002), Vector3.ZERO, _mat_gunmetal)
		# Lower bezel glowing keys
		for k in range(5):
			var kx: float = -0.08 + float(k) * 0.04
			var k_mat: StandardMaterial3D = _mat_pip_amber if side < 0.0 else _mat_pip_cyan
			if k == 0 or k == 4:
				k_mat = _mat_pip_white
			_add_box(mfd_frame, Vector3(0.018, 0.006, 0.005), Vector3(kx, -0.093, 0.009), Vector3.ZERO, k_mat)

	# --- Left & Right Armored Lower Side Consoles (x = ±0.42..±0.84, y = -0.44..-0.14) ---
	for side in [-1.0, 1.0]:
		var console := Node3D.new()
		console.name = "PortSideConsole" if side < 0.0 else "StarboardSideConsole"
		console.position = Vector3(side * 0.55, -0.27, -0.34)
		console.rotation_degrees = Vector3(0.0, -side * 12.0, side * 18.0)
		root.add_child(console)

		# Main angled console hull & brushed steel chamfer lip
		_add_box(console, Vector3(0.28, 0.16, 0.64), Vector3(0.0, -0.06, 0.0), Vector3.ZERO, _mat_gunmetal)
		_add_box(console, Vector3(0.24, 0.014, 0.58), Vector3(-side * 0.01, 0.022, 0.0), Vector3.ZERO, _mat_alloy_dark)
		_add_box(console, Vector3(0.016, 0.020, 0.62), Vector3(-side * 0.135, 0.026, 0.0), Vector3.ZERO, _mat_trim_steel)

		# Classic Imperial illuminated button cluster on aft/mid console deck
		var z_start: float = 0.04 if side < 0.0 else -0.18
		var rows: int = 4 if side < 0.0 else 6
		for r in range(rows):
			var pz: float = z_start + float(r) * 0.056
			for col_i in range(3):
				var px: float = -0.055 + float(col_i) * 0.052
				var pip_mat: StandardMaterial3D = _pick_console_pip(side, r, col_i)
				_add_box(console, Vector3(0.026, 0.007, 0.018), Vector3(px, 0.032, pz), Vector3.ZERO, pip_mat)

		# Tactile metallic toggle switches along outer console ridge
		for sw in range(4):
			var sw_z: float = -0.16 + float(sw) * 0.10
			_add_cylinder(console, 0.004, 0.003, 0.022, Vector3(side * 0.085, 0.038, sw_z), Vector3(0.0, 0.0, -side * 18.0), _mat_trim_steel)

	# Cockpit lower floor & side footwell plates (encloses lower interior)
	_add_box(root, Vector3(0.92, 0.03, 0.90), Vector3(0.0, -0.52, -0.40), Vector3.ZERO, _mat_alloy_dark)
	_add_box(root, Vector3(0.04, 0.28, 0.85), Vector3(-0.68, -0.38, -0.38), Vector3.ZERO, _mat_gunmetal)
	_add_box(root, Vector3(0.04, 0.28, 0.85), Vector3(0.68, -0.38, -0.38), Vector3.ZERO, _mat_gunmetal)


func _build_window_strut_trim() -> void:
	## Hugs the exact outer octagonal rim of the GLB front window at z = -1.25 (radius ~0.735)
	## leaving 100% of the glass panes completely unobstructed.
	var trim_root := Node3D.new()
	trim_root.name = "WindowStrutTrim"
	add_child(trim_root)

	var ring_z: float = -1.25
	var oct_r: float = 0.738
	var seg_len: float = 2.0 * oct_r * sin(PI / 8.0) + 0.015

	for i in range(8):
		var mid_ang: float = (float(i) + 0.5) * (TAU / 8.0)
		var pos := Vector3(cos(mid_ang) * oct_r, sin(mid_ang) * oct_r, ring_z)
		var bar := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(seg_len, 0.026, 0.034)
		bar.mesh = box
		bar.material_override = _mat_alloy_dark
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.position = pos
		bar.rotation.z = mid_ang + PI * 0.5
		trim_root.add_child(bar)

		# Subtle corner telemetry pip on the outer octagonal vertices (clear of center sightline)
		var vert_ang: float = float(i) * (TAU / 8.0)
		var vpos := Vector3(cos(vert_ang) * (oct_r - 0.015), sin(vert_ang) * (oct_r - 0.015), ring_z + 0.018)
		var pip_mat: StandardMaterial3D = _mat_pip_cyan if (i % 2 == 0) else _mat_pip_amber
		_add_box(trim_root, Vector3(0.018, 0.007, 0.006), vpos, Vector3(0.0, 0.0, rad_to_deg(vert_ang + PI * 0.5)), pip_mat)

	# Lower diagonal armored knee-ribs from dash corners to lower octagonal frame (all y <= 0.02)
	for side in [-1.0, 1.0]:
		var start_p := Vector3(side * 0.48, -0.06, -0.66)
		var end_p := Vector3(side * 0.54, -0.34, -1.24)
		_add_strut_between(trim_root, start_p, end_p, 0.018, _mat_gunmetal)


func _build_control_yoke() -> void:
	_yoke_pivot = Node3D.new()
	_yoke_pivot.name = "ControlYokePivot"
	_yoke_pivot.position = YOKE_PIVOT_POS
	add_child(_yoke_pivot)

	# Ribbed armored floor boot collar (stays anchored below pivot)
	_add_cylinder(self, 0.052, 0.068, 0.14, YOKE_PIVOT_POS + Vector3(0.0, -0.12, 0.0), Vector3.ZERO, _mat_rubber_grip)
	_add_cylinder(self, 0.058, 0.058, 0.024, YOKE_PIVOT_POS + Vector3(0.0, -0.05, 0.0), Vector3.ZERO, _mat_trim_steel)

	_yoke_recoil = Node3D.new()
	_yoke_recoil.name = "YokeRecoil"
	_yoke_pivot.add_child(_yoke_recoil)

	# Central articulated steering column
	_add_cylinder(_yoke_recoil, 0.026, 0.032, 0.16, Vector3(0.0, -0.01, 0.0), Vector3(-10.0, 0.0, 0.0), _mat_gunmetal)

	# Center TIE yoke diagnostic hub
	_add_box(_yoke_recoil, Vector3(0.095, 0.064, 0.048), Vector3(0.0, 0.068, -0.012), Vector3(-16.0, 0.0, 0.0), _mat_alloy_dark)
	_add_box(_yoke_recoil, Vector3(0.082, 0.050, 0.008), Vector3(0.0, 0.068, 0.012), Vector3(-16.0, 0.0, 0.0), _mat_trim_steel)
	# 3 Hub status LEDs (cloak cyan, lock status LED, weapons amber)
	_add_box(_yoke_recoil, Vector3(0.014, 0.009, 0.006), Vector3(-0.024, 0.072, 0.016), Vector3(-16.0, 0.0, 0.0), _mat_pip_cyan)
	_add_box(_yoke_recoil, Vector3(0.016, 0.011, 0.006), Vector3(0.0, 0.072, 0.016), Vector3(-16.0, 0.0, 0.0), _mat_yoke_lock_led)
	_add_box(_yoke_recoil, Vector3(0.014, 0.009, 0.006), Vector3(0.024, 0.072, 0.016), Vector3(-16.0, 0.0, 0.0), _mat_pip_amber)

	# Horizontal curved yoke crossbar arms
	for side in [-1.0, 1.0]:
		_add_box(_yoke_recoil, Vector3(0.095, 0.022, 0.024), Vector3(side * 0.084, 0.052, -0.006), Vector3(0.0, -side * 12.0, -side * 12.0), _mat_gunmetal)

		# Twin Imperial TIE curved vertical grips
		var grip := Node3D.new()
		grip.position = Vector3(side * 0.132, 0.088, 0.012)
		grip.rotation_degrees = Vector3(-10.0, -side * 14.0, side * 8.0)
		_yoke_recoil.add_child(grip)

		# Ergonomic grip cylinder + textured rings
		_add_cylinder(grip, 0.015, 0.018, 0.125, Vector3.ZERO, Vector3.ZERO, _mat_rubber_grip)
		_add_cylinder(grip, 0.019, 0.019, 0.014, Vector3(0.0, -0.056, 0.0), Vector3.ZERO, _mat_trim_steel)
		# Upper contoured thumb-guard hood
		_add_box(grip, Vector3(0.036, 0.034, 0.042), Vector3(0.0, 0.068, -0.005), Vector3(-12.0, 0.0, 0.0), _mat_alloy_dark)
		# Glowing red fire-trigger button facing pilot thumb
		_add_cylinder(grip, 0.0085, 0.0085, 0.010, Vector3(-side * 0.006, 0.072, 0.016), Vector3(78.0, 0.0, 0.0), _mat_trigger_red)
		# Secondary trim hat switch
		_add_box(grip, Vector3(0.010, 0.010, 0.008), Vector3(side * 0.009, 0.062, 0.015), Vector3(-12.0, 0.0, 0.0), _mat_pip_amber)


func _build_throttle_and_stygium_core() -> void:
	var quad_root := Node3D.new()
	quad_root.name = "ThrottleAndStygiumCore"
	quad_root.position = THROTTLE_BASE_POS
	add_child(quad_root)

	# --- Left Throttle Quadrant Rail ---
	_add_box(quad_root, Vector3(0.078, 0.038, 0.225), Vector3(0.0, -0.010, 0.0), Vector3.ZERO, _mat_alloy_dark)
	# Recessed slide slot
	_add_box(quad_root, Vector3(0.022, 0.008, 0.185), Vector3(0.0, 0.009, 0.0), Vector3.ZERO, _mat_rubber_grip)
	# Illuminated graduated throttle notch ticks along rail
	for i in range(7):
		var tz: float = 0.078 - float(i) * 0.026
		var tick_mat: StandardMaterial3D = _mat_pip_red if i >= 5 else _mat_pip_amber
		_add_box(quad_root, Vector3(0.012, 0.004, 0.005), Vector3(0.028, 0.011, tz), Vector3.ZERO, tick_mat)

	# Sliding Throttle Handle
	_throttle_lever = Node3D.new()
	_throttle_lever.name = "ThrottleLever"
	_throttle_lever.position = Vector3(0.0, 0.014, 0.0)
	quad_root.add_child(_throttle_lever)

	_add_box(_throttle_lever, Vector3(0.016, 0.074, 0.022), Vector3(0.0, 0.034, 0.0), Vector3.ZERO, _mat_trim_steel)
	# Ergonomic T-grip handle
	_add_box(_throttle_lever, Vector3(0.092, 0.026, 0.044), Vector3(0.012, 0.074, -0.004), Vector3(-10.0, 0.0, 0.0), _mat_rubber_grip)
	_add_box(_throttle_lever, Vector3(0.096, 0.014, 0.016), Vector3(0.012, 0.078, -0.022), Vector3(-10.0, 0.0, 0.0), _mat_gunmetal)
	# Illuminated throttle status bar on top of grip
	_add_box(_throttle_lever, Vector3(0.072, 0.006, 0.010), Vector3(0.012, 0.088, -0.002), Vector3(-10.0, 0.0, 0.0), _mat_throttle_glow)

	# --- Spinning Stygium Crystal Cloak Core (beside throttle) ---
	var core_mount := Node3D.new()
	core_mount.name = "StygiumCoreCage"
	core_mount.position = Vector3(0.092, 0.006, -0.048)
	quad_root.add_child(core_mount)

	# Armored base & upper emitter cap
	_add_cylinder(core_mount, 0.036, 0.042, 0.018, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, _mat_alloy_dark)
	_add_cylinder(core_mount, 0.026, 0.026, 0.008, Vector3(0.0, 0.011, 0.0), Vector3.ZERO, _mat_pip_cyan)
	_add_cylinder(core_mount, 0.028, 0.022, 0.012, Vector3(0.0, 0.084, 0.0), Vector3.ZERO, _mat_alloy_dark)

	# 4 slim armored cage struts
	for i in range(4):
		var a: float = float(i) * (PI * 0.5) + PI * 0.25
		var sx: float = cos(a) * 0.032
		var sz: float = sin(a) * 0.032
		_add_cylinder(core_mount, 0.0032, 0.0032, 0.076, Vector3(sx, 0.043, sz), Vector3.ZERO, _mat_trim_steel)

	# Counter-rotating containment gimbal rings
	var torus_a := TorusMesh.new()
	torus_a.inner_radius = 0.025
	torus_a.outer_radius = 0.029
	torus_a.rings = 24
	torus_a.ring_segments = 10
	_crystal_ring_a = MeshInstance3D.new()
	_crystal_ring_a.mesh = torus_a
	_crystal_ring_a.material_override = _mat_trim_steel
	_crystal_ring_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crystal_ring_a.position = Vector3(0.0, 0.042, 0.0)
	_crystal_ring_a.rotation_degrees = Vector3(38.0, 0.0, 22.0)
	core_mount.add_child(_crystal_ring_a)

	var torus_b := TorusMesh.new()
	torus_b.inner_radius = 0.020
	torus_b.outer_radius = 0.0235
	torus_b.rings = 24
	torus_b.ring_segments = 10
	_crystal_ring_b = MeshInstance3D.new()
	_crystal_ring_b.mesh = torus_b
	_crystal_ring_b.material_override = _mat_pip_cyan
	_crystal_ring_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crystal_ring_b.position = Vector3(0.0, 0.042, 0.0)
	_crystal_ring_b.rotation_degrees = Vector3(-42.0, 90.0, -18.0)
	core_mount.add_child(_crystal_ring_b)

	# Translucent Faceted Octahedron Stygium Crystal + bright inner core
	_crystal_spin = Node3D.new()
	_crystal_spin.name = "StygiumCrystal"
	_crystal_spin.position = Vector3(0.0, 0.042, 0.0)
	core_mount.add_child(_crystal_spin)

	var outer_crystal := MeshInstance3D.new()
	outer_crystal.mesh = _build_octahedron_mesh(0.017, 0.028)
	outer_crystal.material_override = _mat_crystal_outer
	outer_crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crystal_spin.add_child(outer_crystal)

	var inner_crystal := MeshInstance3D.new()
	inner_crystal.mesh = _build_octahedron_mesh(0.0085, 0.0145)
	inner_crystal.material_override = _mat_crystal_core
	inner_crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crystal_spin.add_child(inner_crystal)


func _build_holographic_gunsight() -> void:
	## Projected additive translucent Imperial reticle floating inside the front glass.
	_holo_root = Node3D.new()
	_holo_root.name = "HolographicGunsight"
	_holo_root.position = HOLO_BASE_POS
	add_child(_holo_root)

	# Outer segmented Imperial targeting ring (4 arc quadrants)
	var outer_arc_mesh: ArrayMesh = _build_segmented_ring_mesh(0.074, 0.0785, 4, 0.34)
	var outer_ring := MeshInstance3D.new()
	outer_ring.mesh = outer_arc_mesh
	outer_ring.material_override = _mat_holo_main
	outer_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holo_root.add_child(outer_ring)

	# Inner precision aiming ring
	var inner_ring_mesh: ArrayMesh = _build_segmented_ring_mesh(0.024, 0.0272, 4, 0.16)
	var inner_ring := MeshInstance3D.new()
	inner_ring.mesh = inner_ring_mesh
	inner_ring.material_override = _mat_holo_main
	inner_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holo_root.add_child(inner_ring)

	# Center precision dot
	_add_holo_quad(_holo_root, Vector2(0.0055, 0.0055), Vector3.ZERO, 45.0, _mat_holo_main)

	# 4 Imperial cardinal crosshair ticks + side lead-stadia ticks
	_add_holo_quad(_holo_root, Vector2(0.0032, 0.028), Vector3(0.0, 0.052, 0.0), 0.0, _mat_holo_main)
	_add_holo_quad(_holo_root, Vector2(0.0032, 0.028), Vector3(0.0, -0.052, 0.0), 0.0, _mat_holo_main)
	_add_holo_quad(_holo_root, Vector2(0.032, 0.0032), Vector3(-0.054, 0.0, 0.0), 0.0, _mat_holo_main)
	_add_holo_quad(_holo_root, Vector2(0.032, 0.0032), Vector3(0.054, 0.0, 0.0), 0.0, _mat_holo_main)
	# Subtle range brackets flanking outer ring
	_add_holo_quad(_holo_root, Vector2(0.0030, 0.018), Vector3(-0.095, 0.0, 0.0), 0.0, _mat_holo_main)
	_add_holo_quad(_holo_root, Vector2(0.0030, 0.018), Vector3(0.095, 0.0, 0.0), 0.0, _mat_holo_main)

	# Lock-on diamond ring (scales in & glows bright when has_lock is true)
	_holo_lock_diamond = Node3D.new()
	_holo_lock_diamond.name = "HoloLockDiamond"
	_holo_lock_diamond.visible = false
	_holo_root.add_child(_holo_lock_diamond)
	var d_dist: float = 0.044
	var d_len: float = 0.062
	_add_holo_quad(_holo_lock_diamond, Vector2(d_len, 0.0038), Vector3(0.0, d_dist, 0.0), 0.0, _mat_holo_lock)
	_add_holo_quad(_holo_lock_diamond, Vector2(d_len, 0.0038), Vector3(0.0, -d_dist, 0.0), 0.0, _mat_holo_lock)
	_add_holo_quad(_holo_lock_diamond, Vector2(0.0038, d_len), Vector3(-d_dist, 0.0, 0.0), 0.0, _mat_holo_lock)
	_add_holo_quad(_holo_lock_diamond, Vector2(0.0038, d_len), Vector3(d_dist, 0.0, 0.0), 0.0, _mat_holo_lock)
	_holo_lock_diamond.rotation_degrees.z = 45.0

	# Brief hit-flash diamond burst
	_holo_hit_diamond = Node3D.new()
	_holo_hit_diamond.name = "HoloHitDiamond"
	_holo_hit_diamond.visible = false
	_holo_root.add_child(_holo_hit_diamond)
	_add_holo_quad(_holo_hit_diamond, Vector2(0.036, 0.0045), Vector3(0.0, 0.0, 0.001), 45.0, _mat_holo_hit)
	_add_holo_quad(_holo_hit_diamond, Vector2(0.036, 0.0045), Vector3(0.0, 0.0, 0.001), -45.0, _mat_holo_hit)


func _build_cockpit_lights() -> void:
	# 1. Warm Imperial red/amber instrument fill light
	_ambient_dash_light = OmniLight3D.new()
	_ambient_dash_light.name = "CockpitAmbientFillLight"
	_ambient_dash_light.position = Vector3(0.0, 0.02, -0.44)
	_ambient_dash_light.light_color = Color(1.0, 0.38, 0.18)
	_ambient_dash_light.light_energy = 0.58
	_ambient_dash_light.omni_range = 1.65
	_ambient_dash_light.omni_attenuation = 1.5
	_ambient_dash_light.shadow_enabled = false
	add_child(_ambient_dash_light)

	# 2. Dynamic emerald-green laser muzzle-flash bounce light
	_laser_flash_light = OmniLight3D.new()
	_laser_flash_light.name = "CockpitLaserFlashLight"
	_laser_flash_light.position = Vector3(0.0, 0.09, -1.08)
	_laser_flash_light.light_color = Color(0.2, 1.0, 0.35)
	_laser_flash_light.light_energy = 0.0
	_laser_flash_light.omni_range = 2.6
	_laser_flash_light.omni_attenuation = 1.35
	_laser_flash_light.shadow_enabled = false
	add_child(_laser_flash_light)

	# 3. Dynamic electric-cyan Stygium cloak bounce light
	_cloak_bounce_light = OmniLight3D.new()
	_cloak_bounce_light.name = "CockpitCloakBounceLight"
	_cloak_bounce_light.position = Vector3(-0.24, -0.06, -0.46)
	_cloak_bounce_light.light_color = Color(0.15, 0.85, 1.0)
	_cloak_bounce_light.light_energy = 0.14
	_cloak_bounce_light.omni_range = 2.2
	_cloak_bounce_light.omni_attenuation = 1.4
	_cloak_bounce_light.shadow_enabled = false
	add_child(_cloak_bounce_light)


# ==============================================================================
# PROCEDURAL MESH & GEOMETRY HELPERS
# ==============================================================================
func _build_octahedron_mesh(radius: float, half_height: float) -> ArrayMesh:
	var top := Vector3(0.0, half_height, 0.0)
	var bot := Vector3(0.0, -half_height, 0.0)
	var eq: Array[Vector3] = [
		Vector3(radius, 0.0, 0.0),
		Vector3(0.0, 0.0, radius),
		Vector3(-radius, 0.0, 0.0),
		Vector3(0.0, 0.0, -radius),
	]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(4):
		var p0: Vector3 = eq[i]
		var p1: Vector3 = eq[(i + 1) % 4]
		_add_outward_tri(st, top, p0, p1)
		_add_outward_tri(st, bot, p1, p0)

	return st.commit()


func _add_outward_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var centroid: Vector3 = (a + b + c) / 3.0
	var cross_v: Vector3 = (b - a).cross(c - a)
	# Godot front faces are clockwise when viewed from outside (cross points inward).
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
	var sub_segs: int = 10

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
	mat: Material
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bot_r
	mesh.height = h
	mesh.radial_segments = 16
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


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
	m.roughness = 0.25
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
