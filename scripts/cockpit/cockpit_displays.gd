class_name CockpitDisplays
extends Node3D

## High-Resolution Live Diegetic Cockpit SubViewport MFD Displays (512x320) for TIE/ph Phantom:
## 1. Center Imperial Tactical 3D Radar / Sensor Scope
## 2. Left Armament & Flight Systems MFD (5-Cannon Tri-Wing Schematic + 50% Agility Detent)
## 3. Right Stygium Cloak Core Dual-Harmonic Analyzer & Ship Diagnostics MFD

const SCREEN_RES := Vector2i(512, 320)

var _radar_vp: SubViewport
var _armament_vp: SubViewport
var _cloak_vp: SubViewport

var _radar_ctrl: RadarScreenControl
var _armament_ctrl: ArmamentScreenControl
var _cloak_ctrl: CloakDiagScreenControl

var _radar_mat: StandardMaterial3D
var _armament_mat: StandardMaterial3D
var _cloak_mat: StandardMaterial3D

var _displays_active: bool = true
var _elapsed: float = 0.0


func _ready() -> void:
	name = "CockpitDisplays"
	_build_displays()


func _build_displays() -> void:
	# 1. Center Imperial Tactical Radar / Sensor Scope
	_radar_ctrl = RadarScreenControl.new()
	var radar_pack: Dictionary = _create_screen(
		"CenterRadarScreen",
		_radar_ctrl,
		Vector3(0.0, -0.02, -0.645),
		Vector3(-16.0, 0.0, 0.0),
		Vector2(0.34, 0.20)
	)
	_radar_vp = radar_pack["viewport"] as SubViewport
	_radar_mat = radar_pack["material"] as StandardMaterial3D

	# 2. Left Armament & Flight Systems MFD
	_armament_ctrl = ArmamentScreenControl.new()
	var arm_pack: Dictionary = _create_screen(
		"LeftArmamentScreen",
		_armament_ctrl,
		Vector3(-0.37, -0.09, -0.56),
		Vector3(-14.0, 28.0, 0.0),
		Vector2(0.26, 0.17)
	)
	_armament_vp = arm_pack["viewport"] as SubViewport
	_armament_mat = arm_pack["material"] as StandardMaterial3D

	# 3. Right Stygium Cloak Core & Ship Diagnostics MFD
	_cloak_ctrl = CloakDiagScreenControl.new()
	var cloak_pack: Dictionary = _create_screen(
		"RightCloakDiagScreen",
		_cloak_ctrl,
		Vector3(0.37, -0.09, -0.56),
		Vector3(-14.0, -28.0, 0.0),
		Vector2(0.26, 0.17)
	)
	_cloak_vp = cloak_pack["viewport"] as SubViewport
	_cloak_mat = cloak_pack["material"] as StandardMaterial3D

	set_displays_active(_displays_active)


func _create_screen(
	screen_name: String,
	drawer: Control,
	pos: Vector3,
	rot_deg: Vector3,
	quad_size: Vector2
) -> Dictionary:
	var vp := SubViewport.new()
	vp.name = screen_name + "Viewport"
	vp.size = SCREEN_RES
	vp.transparent_bg = false
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.msaa_2d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(vp)

	drawer.name = screen_name + "Drawer"
	drawer.position = Vector2.ZERO
	drawer.size = Vector2(SCREEN_RES)
	drawer.custom_minimum_size = Vector2(SCREEN_RES)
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
	if active:
		if _radar_ctrl != null:
			_radar_ctrl.queue_redraw()
		if _armament_ctrl != null:
			_armament_ctrl.queue_redraw()
		if _cloak_ctrl != null:
			_cloak_ctrl.queue_redraw()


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

	# Restrained diegetic screen brightness (clean & crisp under 1.85 glow threshold)
	var gain: float = 1.10 + cloak_amount * 0.10 + hit_flash * 0.10
	var tint := Color(gain, gain, gain, 1.0)
	if _radar_mat != null:
		_radar_mat.albedo_color = tint
	if _armament_mat != null:
		_armament_mat.albedo_color = tint
	if _cloak_mat != null:
		_cloak_mat.albedo_color = tint

	if _radar_ctrl != null:
		_radar_ctrl.elapsed = _elapsed
		_radar_ctrl.cloak_amount = cloak_amount
		_radar_ctrl.targets_radar = targets_radar
		_radar_ctrl.has_star_destroyer = has_sd
		_radar_ctrl.star_destroyer_rel = sd_rel
		_radar_ctrl.has_lock = has_lock
		_radar_ctrl.lock_distance = lock_distance
		_radar_ctrl.hit_flash = hit_flash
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
		_cloak_ctrl.hull = hull
		_cloak_ctrl.shields = shields
		_cloak_ctrl.wave = wave
		_cloak_ctrl.score = score
		_cloak_ctrl.hit_flash = hit_flash
		_cloak_ctrl.queue_redraw()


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
# 1. CENTER SCREEN (512x320): IMPERIAL TACTICAL 3D RADAR / SENSOR SCOPE
# ==============================================================================
class RadarScreenControl extends Control:
	var elapsed: float = 0.0
	var cloak_amount: float = 0.0
	var targets_radar: Array = []
	var has_star_destroyer: bool = false
	var star_destroyer_rel: Vector3 = Vector3.ZERO
	var has_lock: bool = false
	var lock_distance: float = 0.0
	var hit_flash: float = 0.0

	const RADAR_RANGE: float = 520.0
	const CENTER := Vector2(256.0, 174.0)
	const RX: float = 178.0
	const RY: float = 92.0

	func _draw() -> void:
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

		# Decorative Imperial micro-telemetry flanks (left & right margins)
		var azm_val: int = int(fmod(elapsed * 32.0, 360.0))
		draw_string(font, Vector2(14.0, 56.0), "SEC 04-K", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)
		draw_string(font, Vector2(14.0, 70.0), "SWP %03d" % azm_val, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)
		draw_string(font, Vector2(14.0, 252.0), "IFF IMP", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)
		draw_string(font, Vector2(14.0, 266.0), "BUS 94.2", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)

		draw_string(font, Vector2(442.0, 56.0), "GAIN 1.8", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)
		draw_string(font, Vector2(442.0, 70.0), "ELV +/-", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)
		# Mini live sensor signal level bars on right flank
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

		# Subtle 45-deg diagonal spokes + cardinal crosshairs + firing cone bounds
		for diag_i in range(4):
			var da: float = PI * 0.25 + float(diag_i) * PI * 0.5
			draw_line(CENTER, CENTER + Vector2(cos(da) * RX, sin(da) * RY), grid_dim, 1.0, true)

		draw_line(CENTER - Vector2(RX + 12.0, 0.0), CENTER + Vector2(RX + 12.0, 0.0), grid_col, 1.2, true)
		draw_line(CENTER - Vector2(0.0, RY + 10.0), CENTER + Vector2(0.0, RY + 10.0), grid_col, 1.2, true)

		var left_cone := CENTER + Vector2(cos(-PI * 0.5 - cone_half_ang) * RX, sin(-PI * 0.5 - cone_half_ang) * RY)
		var right_cone := CENTER + Vector2(cos(-PI * 0.5 + cone_half_ang) * RX, sin(-PI * 0.5 + cone_half_ang) * RY)
		draw_line(CENTER, left_cone, Color(accent.r, accent.g, accent.b, 0.58), 1.4, true)
		draw_line(CENTER, right_cone, Color(accent.r, accent.g, accent.b, 0.58), 1.4, true)

		# Fading radar sweep beam (12-wedge phosphor trail + crisp leading sweep ray)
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
			# Crisp Star Destroyer wedge + bridge notch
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
			# ISD micro-tag badge
			var tag_pos := sd_blip + Vector2(11.0, -4.0)
			draw_rect(Rect2(tag_pos - Vector2(2.0, 10.0), Vector2(28.0, 13.0)), Color(0.06, 0.16, 0.28, 0.85), true)
			draw_rect(Rect2(tag_pos - Vector2(2.0, 10.0), Vector2(28.0, 13.0)), Color(0.55, 0.86, 1.0, 0.80), false, 1.0)
			draw_string(font, tag_pos + Vector2(1.0, 0.0), "ISD", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.84, 0.96, 1.0))

		# Plot all radar targets with crisp elevation stalks, floor crosshairs & lock brackets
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

			# Crisp target elevation stalk + horizontal disc foot tick
			var stalk_col := Color(icon_col.r, icon_col.g, icon_col.b, 0.62)
			draw_line(base_pt, blip_pt, stalk_col, 1.4, true)
			draw_line(base_pt - Vector2(3.5, 0.0), base_pt + Vector2(3.5, 0.0), Color(icon_col.r, icon_col.g, icon_col.b, 0.72), 1.2, true)
			draw_circle(base_pt, 2.0, Color(icon_col.r, icon_col.g, icon_col.b, 0.75))

			# Kind-coded target icon
			_draw_target_icon(blip_pt, kind, icon_col)

			# Lock-on diamond brackets + vector line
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

		if has_lock:
			var lck_str: String = "TARGET LOCK // %dM" % int(roundf(maxf(lock_distance, 0.0)))
			draw_string(font, Vector2(286.0, size.y - 17.0), lck_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.32, 1.0, 0.52))
		else:
			draw_string(font, Vector2(342.0, size.y - 17.0), "ACTIVE SCAN...", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, primary)

		if hit_flash > 0.05:
			draw_rect(Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0), Color(1.0, 0.16, 0.12, hit_flash * 0.72), false, 4.0)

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
# 2. LEFT SCREEN (512x320): ARMAMENT & FLIGHT SYSTEMS MFD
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
		var micro_col := Color(frame_col.r, frame_col.g, frame_col.b, 0.52)

		draw_rect(Rect2(Vector2.ZERO, size), bg_col, true)
		for y_px in range(0, int(size.y), 3):
			draw_line(Vector2(0.0, float(y_px)), Vector2(size.x, float(y_px)), Color(0.0, 0.0, 0.0, 0.18), 1.0)

		draw_rect(Rect2(4.0, 4.0, size.x - 8.0, size.y - 8.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.44), false, 1.5)
		_draw_corner_brackets(Rect2(7.0, 7.0, size.x - 14.0, size.y - 14.0), 15.0, frame_col)

		# Header bar
		draw_rect(Rect2(10.0, 10.0, size.x - 20.0, 26.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.15), true)
		draw_line(Vector2(10.0, 36.0), Vector2(size.x - 10.0, 36.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.40), 1.2)
		draw_string(font, Vector2(18.0, 28.0), "ARMAMENT // FLIGHT SYS", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, label_col)

		var mode_tag: String = _short_fire_mode(fire_mode)
		var badge_rect := Rect2(368.0, 13.0, 126.0, 20.0)
		draw_rect(badge_rect, Color(0.16, 0.92, 0.42, 0.18), true)
		draw_rect(badge_rect, Color(0.24, 1.0, 0.48, 0.88), false, 1.3)
		draw_string(font, Vector2(380.0, 27.5), mode_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.46, 1.0, 0.64))

		# Vertical divider between upgraded 5-cannon schematic & flight telemetry
		draw_line(Vector2(268.0, 42.0), Vector2(268.0, 276.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.34), 1.3)

		# Left panel: Upgraded Tri-Wing TIE/ph Phantom 5-Cannon Schematic
		draw_string(font, Vector2(18.0, 54.0), "L-S9.3 // 5X CANNON", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)
		_draw_cannon_schematic(font, frame_col, label_col)

		# Right panel: Laser Capacitor, Speed, Throttle (with 50% agility sweet-spot) & Boost
		var rx: float = 282.0
		var rw: float = 212.0

		# Laser Capacitor
		draw_string(font, Vector2(rx, 58.0), "LASER CAPACITOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, label_col)
		var cap_col: Color = Color(0.24, 1.0, 0.46) if weapon_energy > 0.25 else Color(1.0, 0.28, 0.18)
		draw_string(font, Vector2(rx + rw - 44.0, 58.0), "%3d%%" % int(roundf(weapon_energy * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, cap_col)
		_draw_segmented_bar(Rect2(rx, 64.0, rw, 20.0), weapon_energy, 16, cap_col)

		# Velocity Digital Readout
		draw_string(font, Vector2(rx, 106.0), "ION VELOCITY", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, label_col)
		draw_string(font, Vector2(rx + rw - 54.0, 106.0), "MGLT %02d" % int(clampf(absf(speed) * 0.42, 0.0, 99.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, micro_col)
		var spd_box := Rect2(rx, 112.0, rw, 40.0)
		var spd_col: Color = Color(1.0, 0.38, 0.14) if is_boosting else Color(0.96, 0.90, 0.74).lerp(Color(0.68, 0.98, 1.0), c)
		draw_rect(spd_box, Color(spd_col.r, spd_col.g, spd_col.b, 0.10), true)
		draw_rect(spd_box, Color(spd_col.r, spd_col.g, spd_col.b, 0.48), false, 1.3)
		draw_string(font, Vector2(rx + 12.0, 140.0), "%03d M/S" % int(roundf(absf(speed))), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, spd_col)
		if is_boosting:
			draw_rect(Rect2(rx + 146.0, 121.0, 56.0, 22.0), Color(1.0, 0.24, 0.10, 0.28), true)
			draw_rect(Rect2(rx + 146.0, 121.0, 56.0, 22.0), Color(1.0, 0.34, 0.14, 0.92), false, 1.2)
			draw_string(font, Vector2(rx + 156.0, 136.5), "BST", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.45, 0.22))

		# Throttle bar WITH distinct 50% agility sweet-spot marker!
		var in_sweet_spot: bool = (not is_boosting) and absf(throttle - 0.5) < 0.08
		draw_string(font, Vector2(rx, 174.0), "THROTTLE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, label_col)
		var thr_txt: String = "MAX+" if is_boosting else "%3d%%" % int(roundf(throttle * 100.0))
		var thr_col: Color = Color(1.0, 0.30, 0.12) if is_boosting else (Color(1.0, 0.88, 0.46) if in_sweet_spot else Color(1.0, 0.68, 0.20))
		draw_string(font, Vector2(rx + rw - 44.0, 174.0), thr_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, thr_col)
		var thr_rect := Rect2(rx, 182.0, rw, 20.0)
		_draw_segmented_bar(thr_rect, 1.0 if is_boosting else throttle, 16, thr_col)

		# 50% Agility Sweet-Spot Detent Chevrons & Highlight Line
		var sweet_x: float = thr_rect.position.x + thr_rect.size.x * 0.5
		var sweet_col: Color = Color(1.0, 0.96, 0.72, 1.0) if in_sweet_spot else Color(0.95, 0.86, 0.52, 0.82)
		draw_line(Vector2(sweet_x, thr_rect.position.y - 4.0), Vector2(sweet_x, thr_rect.end.y + 4.0), sweet_col, 2.0)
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
		draw_string(font, Vector2(sweet_x + 8.0, 174.0), "OPT 50%", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sweet_col)

		# Ion Boost Energy bar
		draw_string(font, Vector2(rx, 232.0), "ION BOOST", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, label_col)
		draw_string(font, Vector2(rx + rw - 44.0, 232.0), "%3d%%" % int(roundf(boost_energy * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.74, 0.28))
		var bst_col: Color = Color(1.0, 0.42, 0.14) if is_boosting else Color(0.98, 0.72, 0.22)
		_draw_segmented_bar(Rect2(rx, 238.0, rw, 20.0), boost_energy, 16, bst_col)

		# Bottom mode selector strip
		var modes: Array[String] = ["ALTERNATING", "TRI-WING", "5-CANNON SALVO"]
		var tab_w: float = 158.0
		for i in range(3):
			var tab_rect := Rect2(14.0 + float(i) * (tab_w + 5.0), 283.0, tab_w, 24.0)
			var selected: bool = (fire_mode == i)
			var tab_col: Color = Color(0.26, 1.0, 0.50) if selected else Color(frame_col.r, frame_col.g, frame_col.b, 0.36)
			if selected:
				draw_rect(tab_rect, Color(0.18, 0.92, 0.44, 0.22), true)
				draw_rect(Rect2(tab_rect.position.x, tab_rect.position.y, tab_rect.size.x, 3.0), tab_col, true)
			draw_rect(tab_rect, tab_col, false, 1.3)
			draw_string(font, tab_rect.position + Vector2(18.0, 17.0), modes[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tab_col)

		if hit_flash > 0.05:
			draw_rect(Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0), Color(1.0, 0.16, 0.12, hit_flash * 0.70), false, 4.0)

	func _draw_cannon_schematic(font: Font, frame_col: Color, label_col: Color) -> void:
		var sc := Vector2(138.0, 166.0)
		var wire_col := Color(frame_col.r, frame_col.g, frame_col.b, 0.66)
		var rib_col := Color(frame_col.r, frame_col.g, frame_col.b, 0.30)
		var fill_col := Color(frame_col.r, frame_col.g, frame_col.b, 0.12)

		# Subtle alignment crosshair behind TIE Phantom schematic
		draw_line(sc - Vector2(104.0, 0.0), sc + Vector2(104.0, 0.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.14), 1.0)
		draw_line(sc - Vector2(0.0, 96.0), sc + Vector2(0.0, 96.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.14), 1.0)

		# Detailed Tri-Wing TIE/ph Phantom silhouette (3 swept armored wings + solar ribs)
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

		# Wing solar-array structural ribs
		draw_line(sc + Vector2(0.0, -24.0), sc + Vector2(0.0, -86.0), rib_col, 1.1, true)
		draw_line(sc + Vector2(-16.0, 14.0), sc + Vector2(-84.0, 50.0), rib_col, 1.1, true)
		draw_line(sc + Vector2(16.0, 14.0), sc + Vector2(84.0, 50.0), rib_col, 1.1, true)

		# Central octagonal cockpit pod + inner viewport octagon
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
		# Chin cannon pylon struts
		draw_line(sc + Vector2(-14.0, 22.0), sc + Vector2(-28.0, 40.0), wire_col, 1.4, true)
		draw_line(sc + Vector2(14.0, 22.0), sc + Vector2(28.0, 40.0), wire_col, 1.4, true)

		# 5 Cannon positions matching GameConfig.CANNON_LABELS: TOP, PORT, STBD, CHIN-L, CHIN-R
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
			var idle_col := Color(0.26, 0.62, 0.40, 0.88)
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
				return "ALTERNATING"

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
# 3. RIGHT SCREEN (512x320): STYGIUM CLOAK ANALYZER & SHIP DIAGNOSTICS MFD
# ==============================================================================
class CloakDiagScreenControl extends Control:
	var elapsed: float = 0.0
	var cloak_active: bool = false
	var cloak_amount: float = 0.0
	var cloak_energy: float = 1.0
	var hull: float = 1.0
	var shields: float = 1.0
	var wave: int = 1
	var score: int = 0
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
		draw_string(font, Vector2(18.0, 28.0), "STYGIUM CORE // DIAG", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.78, 0.96, 1.0))

		# Cloak status badge
		var status_txt: String
		var status_col: Color
		if engaged:
			status_txt = "CLOAK ENGAGED"
			status_col = Color(0.28, 1.0, 1.0)
		elif cloak_energy >= 0.25:
			status_txt = "CLOAK READY"
			status_col = Color(0.46, 0.88, 1.0)
		else:
			status_txt = "RECHARGING"
			status_col = Color(1.0, 0.66, 0.20)

		var badge := Rect2(332.0, 13.0, 162.0, 20.0)
		var badge_pulse: float = (0.72 + 0.28 * sin(elapsed * 8.0)) if engaged else 0.85
		draw_rect(badge, Color(status_col.r, status_col.g, status_col.b, 0.18 * badge_pulse), true)
		draw_rect(badge, Color(status_col.r, status_col.g, status_col.b, 0.88), false, 1.3)
		draw_string(font, Vector2(344.0, 27.5), status_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, status_col)

		# --- Dual-Harmonic Stygium Crystal Analyzer Scope ---
		var wave_rect := Rect2(16.0, 44.0, 404.0, 96.0)
		draw_rect(wave_rect, Color(0.005, 0.012, 0.022, 0.94), true)
		draw_rect(wave_rect, Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.46), false, 1.3)

		var mid_y: float = wave_rect.position.y + wave_rect.size.y * 0.5
		draw_line(Vector2(wave_rect.position.x, mid_y), Vector2(wave_rect.end.x, mid_y), Color(0.18, 0.64, 0.82, 0.24), 1.0)
		draw_line(Vector2(wave_rect.position.x, mid_y - 24.0), Vector2(wave_rect.end.x, mid_y - 24.0), Color(0.18, 0.64, 0.82, 0.12), 1.0)
		draw_line(Vector2(wave_rect.position.x, mid_y + 24.0), Vector2(wave_rect.end.x, mid_y + 24.0), Color(0.18, 0.64, 0.82, 0.12), 1.0)
		for gx in range(1, 8):
			var vx: float = wave_rect.position.x + wave_rect.size.x * (float(gx) / 8.0)
			draw_line(Vector2(vx, wave_rect.position.y), Vector2(vx, wave_rect.end.y), Color(0.18, 0.64, 0.82, 0.16), 1.0)

		# Dual-harmonic waveforms + clean vertical CRT carrier fill (never self-intersecting)
		var samples: int = 84
		var pts_primary := PackedVector2Array()
		var pts_harmonic := PackedVector2Array()
		var speed_mult: float = lerpf(2.8, 10.8, c)
		var amp_scale: float = lerpf(13.0, 34.0, c) * (0.35 + 0.65 * cloak_energy)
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
		draw_string(font, Vector2(24.0, 132.0), "COH %02d%% // DUAL-HARM" % coh_pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.56, 0.80, 1.0, 0.78))
		if engaged:
			draw_string(font, Vector2(314.0, 60.0), "PHASE LOCK", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.42, 1.0, 1.0))

		# Mini Stygium Crystal Resonance Diagram Box on right of scope
		var crys_box := Rect2(428.0, 44.0, 68.0, 96.0)
		draw_rect(crys_box, Color(0.006, 0.015, 0.026, 0.92), true)
		draw_rect(crys_box, Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.44), false, 1.2)
		var cc := crys_box.position + Vector2(34.0, 46.0)
		var ring_r: float = 20.0 + sin(elapsed * lerpf(3.0, 11.0, c)) * 2.5
		draw_arc(cc, ring_r, 0.0, TAU, 24, Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.45 + c * 0.40), 1.4, true)
		var c_poly := PackedVector2Array([
			cc + Vector2(0.0, -22.0),
			cc + Vector2(11.0, -6.0),
			cc + Vector2(11.0, 6.0),
			cc + Vector2(0.0, 22.0),
			cc + Vector2(-11.0, 6.0),
			cc + Vector2(-11.0, -6.0),
		])
		draw_colored_polygon(c_poly, Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.24 + c * 0.40))
		var c_out := PackedVector2Array(c_poly)
		c_out.append(c_poly[0])
		draw_polyline(c_out, Color(0.76, 1.0, 1.0, 0.92), 1.5, true)
		draw_string(font, Vector2(438.0, 133.0), "CORE 09", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.60, 0.90, 1.0, 0.85))

		# --- Diagnostic Bars (Cloak Charge, Deflector Shields, Hull Integrity) ---
		# Cloak Charge
		draw_string(font, Vector2(18.0, 162.0), "STYGIUM MATRIX CHARGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.76, 0.95, 1.0))
		draw_string(font, Vector2(446.0, 162.0), "%3d%%" % int(roundf(cloak_energy * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, cyan_main)
		_draw_bar(Rect2(16.0, 168.0, 480.0, 20.0), cloak_energy, 24, cyan_main)

		# Deflector Shields
		draw_string(font, Vector2(18.0, 208.0), "DEFLECTOR SHIELDS", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.68, 0.88, 1.0))
		var sh_col := Color(0.30, 0.76, 1.0)
		draw_string(font, Vector2(446.0, 208.0), "%3d%%" % int(roundf(shields * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, sh_col)
		_draw_bar(Rect2(16.0, 214.0, 480.0, 18.0), shields, 24, sh_col)

		# Hull Integrity
		draw_string(font, Vector2(18.0, 252.0), "DURASTEEL HULL INTEGRITY", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.84, 0.94, 0.88))
		var hull_col: Color = Color(0.28, 0.96, 0.52)
		if hull < 0.30:
			hull_col = Color(1.0, 0.24, 0.18)
		elif hull < 0.60:
			hull_col = Color(1.0, 0.74, 0.20)
		draw_string(font, Vector2(446.0, 252.0), "%3d%%" % int(roundf(hull * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, hull_col)
		_draw_bar(Rect2(16.0, 258.0, 480.0, 18.0), hull, 24, hull_col)

		# Bottom footer: Wave, System State & Score
		draw_rect(Rect2(10.0, 286.0, size.x - 20.0, 24.0), Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.12), true)
		draw_line(Vector2(10.0, 286.0), Vector2(size.x - 10.0, 286.0), Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.36), 1.2)
		draw_string(font, Vector2(18.0, 303.0), "WAVE %02d" % maxi(wave, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.78, 0.34))
		var sys_txt: String = "HULL ALERT" if hull < 0.35 else "SYS NOMINAL"
		var sys_col: Color = Color(1.0, 0.28, 0.20) if hull < 0.35 else Color(0.40, 0.94, 0.62)
		draw_string(font, Vector2(174.0, 303.0), sys_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, sys_col)
		draw_string(font, Vector2(332.0, 303.0), "SCORE %07d" % maxi(score, 0), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.78, 0.98, 1.0))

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
