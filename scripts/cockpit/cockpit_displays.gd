class_name CockpitDisplays
extends Node3D

## Live diegetic cockpit SubViewport MFD displays for the TIE/ph Phantom:
## 1. Center Imperial Tactical 3D Radar / Sensor Scope
## 2. Left Armament & Flight Systems MFD
## 3. Right Stygium Cloak Core & Ship Diagnostics MFD

const SCREEN_RES := Vector2i(320, 200)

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
	mat.albedo_color = Color(1.16, 1.16, 1.16, 1.0)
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

	# Subtle brightness boost during stealth / hit feedback
	var gain: float = 1.15 + cloak_amount * 0.14 + hit_flash * 0.12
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
# 1. CENTER SCREEN: IMPERIAL TACTICAL 3D RADAR / SENSOR SCOPE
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
	const CENTER := Vector2(160.0, 108.0)
	const RX: float = 112.0
	const RY: float = 60.0

	func _draw() -> void:
		var font: Font = ThemeDB.fallback_font
		var c: float = clampf(cloak_amount, 0.0, 1.0)
		var stealth_on: bool = c > 0.1

		# Color palette smoothly morphs from Imperial Red/Amber -> Stygium Electric Cyan
		var bg_col: Color = Color(0.028, 0.008, 0.010).lerp(Color(0.006, 0.022, 0.036), c)
		var primary: Color = Color(1.0, 0.30, 0.14).lerp(Color(0.16, 0.94, 1.0), c)
		var accent: Color = Color(1.0, 0.68, 0.22).lerp(Color(0.55, 0.98, 1.0), c)
		var grid_col: Color = Color(0.82, 0.22, 0.12, 0.42).lerp(Color(0.12, 0.78, 0.96, 0.44), c)
		var grid_dim: Color = Color(0.58, 0.15, 0.09, 0.24).lerp(Color(0.08, 0.52, 0.68, 0.26), c)

		draw_rect(Rect2(Vector2.ZERO, size), bg_col, true)

		# Subtle CRT scanlines
		var scan_col := Color(0.0, 0.0, 0.0, 0.22)
		for y_px in range(0, int(size.y), 4):
			draw_line(Vector2(0.0, float(y_px)), Vector2(size.x, float(y_px)), scan_col, 1.0)

		# Outer tactical border + corner brackets
		var border_col: Color = primary.lerp(Color(1.0, 0.15, 0.15), hit_flash * 0.85)
		draw_rect(Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0), Color(border_col.r, border_col.g, border_col.b, 0.45), false, 1.5)
		_draw_corner_brackets(Rect2(5.0, 5.0, size.x - 10.0, size.y - 10.0), 10.0, border_col)

		# Top header strip
		draw_rect(Rect2(6.0, 6.0, size.x - 12.0, 18.0), Color(primary.r, primary.g, primary.b, 0.14), true)
		var title_txt: String = "STYG-SCOPE // CLOAK" if stealth_on else "IMP TAC-SCOPE // MK.IV"
		draw_string(font, Vector2(12.0, 19.0), title_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, accent)

		if stealth_on:
			var pulse: float = 0.65 + 0.35 * sin(elapsed * 7.0)
			var pill_rect := Rect2(204.0, 8.0, 106.0, 14.0)
			draw_rect(pill_rect, Color(0.08, 0.88, 1.0, 0.24 * pulse), true)
			draw_rect(pill_rect, Color(0.25, 0.96, 1.0, 0.92), false, 1.2)
			draw_string(font, Vector2(211.0, 19.0), "STEALTH ACTIVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.75, 1.0, 1.0))
		else:
			draw_string(font, Vector2(246.0, 19.0), "RNG 520M", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, primary)

		# Forward sensor cone fill
		var cone_pts := PackedVector2Array()
		cone_pts.append(CENTER)
		var cone_half_ang: float = deg_to_rad(28.0)
		for i in range(9):
			var t: float = float(i) / 8.0
			var a: float = -PI * 0.5 - cone_half_ang + t * (cone_half_ang * 2.0)
			cone_pts.append(CENTER + Vector2(cos(a) * RX, sin(a) * RY))
		draw_colored_polygon(cone_pts, Color(primary.r, primary.g, primary.b, 0.11))

		# Concentric 3D elliptical radar rings
		_draw_ellipse(CENTER, RX * 0.33, RY * 0.33, grid_dim, 1.0)
		_draw_ellipse(CENTER, RX * 0.66, RY * 0.66, grid_col, 1.2)
		_draw_ellipse(CENTER, RX, RY, Color(primary.r, primary.g, primary.b, 0.72), 1.6)

		# Crosshairs & forward firing cone lines
		draw_line(CENTER - Vector2(RX + 8.0, 0.0), CENTER + Vector2(RX + 8.0, 0.0), grid_col, 1.0)
		draw_line(CENTER - Vector2(0.0, RY + 6.0), CENTER + Vector2(0.0, RY + 6.0), grid_col, 1.0)

		var left_cone := CENTER + Vector2(cos(-PI * 0.5 - cone_half_ang) * RX, sin(-PI * 0.5 - cone_half_ang) * RY)
		var right_cone := CENTER + Vector2(cos(-PI * 0.5 + cone_half_ang) * RX, sin(-PI * 0.5 + cone_half_ang) * RY)
		draw_line(CENTER, left_cone, Color(accent.r, accent.g, accent.b, 0.55), 1.2)
		draw_line(CENTER, right_cone, Color(accent.r, accent.g, accent.b, 0.55), 1.2)

		# Subtle rotating radar sweep line
		var sweep_ang: float = fmod(elapsed * 2.1, TAU) - PI * 0.5
		var sweep_end := CENTER + Vector2(cos(sweep_ang) * RX, sin(sweep_ang) * RY)
		draw_line(CENTER, sweep_end, Color(accent.r, accent.g, accent.b, 0.35), 1.2)

		# Cardinal ticks
		draw_string(font, Vector2(CENTER.x - 9.0, CENTER.y - RY - 8.0), "FWD", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, accent)

		# Plot Imperial Star Destroyer (blue/white triangle)
		if has_star_destroyer:
			var sd_proj: Dictionary = _project_rel(star_destroyer_rel, RADAR_RANGE * 1.45)
			var sd_base: Vector2 = sd_proj["base"]
			var sd_blip: Vector2 = sd_proj["blip"]
			draw_line(sd_base, sd_blip, Color(0.55, 0.82, 1.0, 0.65), 1.2)
			draw_circle(sd_base, 1.8, Color(0.55, 0.82, 1.0, 0.7))
			var tri := PackedVector2Array([
				sd_blip + Vector2(0.0, -7.5),
				sd_blip + Vector2(-5.5, 5.0),
				sd_blip + Vector2(5.5, 5.0),
			])
			draw_colored_polygon(tri, Color(0.52, 0.84, 1.0, 0.92))
			tri.append(tri[0])
			draw_polyline(tri, Color(0.95, 0.98, 1.0, 0.95), 1.2)
			draw_string(font, sd_blip + Vector2(7.0, 3.0), "ISD", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.75, 0.92, 1.0))

		# Plot all radar targets with elevation stalks, kind icons & lock-on diamond brackets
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

			# Elevation stalk & disc foot dot
			var stalk_col := Color(icon_col.r, icon_col.g, icon_col.b, 0.55)
			draw_line(base_pt, blip_pt, stalk_col, 1.1)
			draw_circle(base_pt, 1.5, Color(icon_col.r, icon_col.g, icon_col.b, 0.65))

			# Kind-coded target icon
			_draw_target_icon(blip_pt, kind, icon_col)

			# Lock-on diamond brackets + vector line
			if is_locked:
				var l_pulse: float = 0.72 + 0.28 * sin(elapsed * 12.0)
				var l_col := Color(0.28, 1.0, 0.48, l_pulse)
				draw_line(CENTER, blip_pt, Color(0.28, 1.0, 0.48, 0.28), 1.0)
				_draw_lock_diamond(blip_pt, 8.5 + sin(elapsed * 8.0) * 1.2, l_col)

		# Center player TIE Phantom marker
		var p_tri := PackedVector2Array([
			CENTER + Vector2(0.0, -5.0),
			CENTER + Vector2(-4.5, 4.0),
			CENTER + Vector2(0.0, 1.8),
			CENTER + Vector2(4.5, 4.0),
		])
		draw_colored_polygon(p_tri, Color(0.95, 0.98, 1.0, 0.95))

		# Bottom telemetry footer
		draw_rect(Rect2(6.0, size.y - 22.0, size.x - 12.0, 16.0), Color(primary.r, primary.g, primary.b, 0.11), true)
		draw_string(font, Vector2(12.0, size.y - 10.0), "TGT: %02d" % target_count, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, accent)

		if has_lock:
			var lck_str: String = "LOCK // %dM" % int(roundf(maxf(lock_distance, 0.0)))
			draw_string(font, Vector2(184.0, size.y - 10.0), lck_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.32, 1.0, 0.50))
		else:
			draw_string(font, Vector2(216.0, size.y - 10.0), "SCANNING...", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, primary)

		# Hit flash overlay border
		if hit_flash > 0.05:
			draw_rect(Rect2(2.0, 2.0, size.x - 4.0, size.y - 4.0), Color(1.0, 0.16, 0.12, hit_flash * 0.75), false, 3.0)

	func _project_rel(rel: Vector3, max_range: float) -> Dictionary:
		# Ship local space: +X right, +Y up, -Z forward
		var nx: float = rel.x / max_range
		var nz: float = rel.z / max_range
		var planar := Vector2(nx, nz)
		var dist_n: float = planar.length()
		var clamped: bool = dist_n > 0.96
		if clamped and dist_n > 0.0001:
			planar = planar / dist_n * 0.96
		var base_pt := CENTER + Vector2(planar.x * RX, planar.y * RY)
		var elev: float = clampf(rel.y / max_range, -0.62, 0.62) * 44.0
		var blip_pt := Vector2(
			clampf(base_pt.x, 14.0, 306.0),
			clampf(base_pt.y - elev, 28.0, 172.0)
		)
		return {
			"base": base_pt,
			"blip": blip_pt,
			"clamped": clamped,
		}

	func _kind_color(kind: int) -> Color:
		match kind:
			GameConfig.TargetKind.FIGHTER:
				return Color(1.0, 0.24, 0.24)
			GameConfig.TargetKind.TURRET:
				return Color(1.0, 0.45, 0.18)
			GameConfig.TargetKind.RING:
				return Color(0.30, 1.0, 0.65)
			_:
				return Color(1.0, 0.74, 0.20)

	func _draw_target_icon(pos: Vector2, kind: int, col: Color) -> void:
		match kind:
			GameConfig.TargetKind.FIGHTER:
				var pts := PackedVector2Array([
					pos + Vector2(0.0, -4.5),
					pos + Vector2(4.0, 0.0),
					pos + Vector2(0.0, 4.5),
					pos + Vector2(-4.0, 0.0),
				])
				draw_colored_polygon(pts, col)
			GameConfig.TargetKind.TURRET:
				draw_rect(Rect2(pos - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), col, true)
			GameConfig.TargetKind.RING:
				draw_arc(pos, 4.5, 0.0, TAU, 16, col, 1.6, true)
			_:
				draw_circle(pos, 3.2, col)

	func _draw_lock_diamond(pos: Vector2, r: float, col: Color) -> void:
		var pts := PackedVector2Array([
			pos + Vector2(0.0, -r),
			pos + Vector2(r, 0.0),
			pos + Vector2(0.0, r),
			pos + Vector2(-r, 0.0),
			pos + Vector2(0.0, -r),
		])
		draw_polyline(pts, col, 1.6, true)

	func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color, width: float) -> void:
		var pts := PackedVector2Array()
		var segs: int = 44
		for i in range(segs + 1):
			var a: float = (float(i) / float(segs)) * TAU
			pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
		draw_polyline(pts, col, width, true)

	func _draw_corner_brackets(rect: Rect2, len_px: float, col: Color) -> void:
		var x0: float = rect.position.x
		var y0: float = rect.position.y
		var x1: float = rect.end.x
		var y1: float = rect.end.y
		draw_line(Vector2(x0, y0), Vector2(x0 + len_px, y0), col, 1.8)
		draw_line(Vector2(x0, y0), Vector2(x0, y0 + len_px), col, 1.8)
		draw_line(Vector2(x1, y0), Vector2(x1 - len_px, y0), col, 1.8)
		draw_line(Vector2(x1, y0), Vector2(x1, y0 + len_px), col, 1.8)
		draw_line(Vector2(x0, y1), Vector2(x0 + len_px, y1), col, 1.8)
		draw_line(Vector2(x0, y1), Vector2(x0, y1 - len_px), col, 1.8)
		draw_line(Vector2(x1, y1), Vector2(x1 - len_px, y1), col, 1.8)
		draw_line(Vector2(x1, y1), Vector2(x1, y1 - len_px), col, 1.8)


# ==============================================================================
# 2. LEFT SCREEN: ARMAMENT & FLIGHT SYSTEMS MFD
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

		# Graceful fallback if caller pulses fire_flash without populating fired_cannons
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

		var bg_col: Color = Color(0.015, 0.022, 0.020).lerp(Color(0.008, 0.022, 0.032), c)
		var frame_col: Color = Color(0.92, 0.44, 0.18).lerp(Color(0.18, 0.88, 1.0), c)
		var label_col: Color = Color(0.95, 0.78, 0.56).lerp(Color(0.70, 0.96, 1.0), c)

		draw_rect(Rect2(Vector2.ZERO, size), bg_col, true)
		for y_px in range(0, int(size.y), 4):
			draw_line(Vector2(0.0, float(y_px)), Vector2(size.x, float(y_px)), Color(0.0, 0.0, 0.0, 0.20), 1.0)

		draw_rect(Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.50), false, 1.5)

		# Header bar
		draw_rect(Rect2(6.0, 6.0, size.x - 12.0, 18.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.16), true)
		draw_string(font, Vector2(12.0, 19.0), "ARMAMENT // SYS", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, label_col)

		var mode_tag: String = _short_fire_mode(fire_mode)
		var badge_rect := Rect2(226.0, 8.0, 84.0, 14.0)
		draw_rect(badge_rect, Color(0.16, 0.92, 0.42, 0.18), true)
		draw_rect(badge_rect, Color(0.24, 1.0, 0.48, 0.85), false, 1.0)
		draw_string(font, Vector2(232.0, 19.0), mode_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.45, 1.0, 0.62))

		# Divider line between left schematic and right flight telemetry
		draw_line(Vector2(168.0, 28.0), Vector2(168.0, 174.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.32), 1.0)

		# Left panel: Tri-Wing TIE Phantom 5-Cannon Schematic
		_draw_cannon_schematic(font, frame_col, label_col)

		# Right panel: Laser Capacitor, Speed, Throttle & Boost
		var rx: float = 178.0
		var rw: float = 130.0

		# Laser Capacitor
		draw_string(font, Vector2(rx, 41.0), "LASER CAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, label_col)
		draw_string(font, Vector2(rx + rw - 32.0, 41.0), "%3d%%" % int(roundf(weapon_energy * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.45, 1.0, 0.60))
		var cap_col: Color = Color(0.22, 1.0, 0.44) if weapon_energy > 0.25 else Color(1.0, 0.28, 0.18)
		_draw_segmented_bar(Rect2(rx, 46.0, rw, 13.0), weapon_energy, 12, cap_col)

		# Speed Readout
		draw_string(font, Vector2(rx, 77.0), "VELOCITY", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, label_col)
		var spd_box := Rect2(rx, 81.0, rw, 26.0)
		var spd_col: Color = Color(1.0, 0.38, 0.14) if is_boosting else Color(0.95, 0.88, 0.72).lerp(Color(0.65, 0.98, 1.0), c)
		draw_rect(spd_box, Color(spd_col.r, spd_col.g, spd_col.b, 0.10), true)
		draw_rect(spd_box, Color(spd_col.r, spd_col.g, spd_col.b, 0.45), false, 1.0)
		draw_string(font, Vector2(rx + 8.0, 100.0), "%03d M/S" % int(roundf(absf(speed))), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, spd_col)
		if is_boosting:
			draw_string(font, Vector2(rx + 88.0, 98.0), "BST", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.30, 0.12))

		# Throttle bar
		draw_string(font, Vector2(rx, 122.0), "THROTTLE", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, label_col)
		var thr_txt: String = "MAX+" if is_boosting else "%3d%%" % int(roundf(throttle * 100.0))
		var thr_col: Color = Color(1.0, 0.30, 0.12) if is_boosting else Color(1.0, 0.68, 0.20)
		draw_string(font, Vector2(rx + rw - 32.0, 122.0), thr_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, thr_col)
		_draw_segmented_bar(Rect2(rx, 127.0, rw, 12.0), 1.0 if is_boosting else throttle, 12, thr_col)

		# Boost Energy bar
		draw_string(font, Vector2(rx, 153.0), "ION BOOST", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, label_col)
		draw_string(font, Vector2(rx + rw - 32.0, 153.0), "%3d%%" % int(roundf(boost_energy * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.72, 0.26))
		var bst_col: Color = Color(1.0, 0.42, 0.14) if is_boosting else Color(0.98, 0.72, 0.22)
		_draw_segmented_bar(Rect2(rx, 158.0, rw, 12.0), boost_energy, 12, bst_col)

		# Bottom mode selector strip
		var modes: Array[String] = ["ALT", "TRI-WING", "5-SALVO"]
		var tab_w: float = 98.0
		for i in range(3):
			var tab_rect := Rect2(9.0 + float(i) * (tab_w + 4.0), 178.0, tab_w, 15.0)
			var selected: bool = (fire_mode == i)
			var tab_col: Color = Color(0.24, 1.0, 0.48) if selected else Color(frame_col.r, frame_col.g, frame_col.b, 0.35)
			if selected:
				draw_rect(tab_rect, Color(0.18, 0.92, 0.42, 0.22), true)
			draw_rect(tab_rect, tab_col, false, 1.1)
			draw_string(font, tab_rect.position + Vector2(18.0, 11.0), modes[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, tab_col)

		if hit_flash > 0.05:
			draw_rect(Rect2(2.0, 2.0, size.x - 4.0, size.y - 4.0), Color(1.0, 0.16, 0.12, hit_flash * 0.70), false, 3.0)

	func _draw_cannon_schematic(font: Font, frame_col: Color, label_col: Color) -> void:
		var sc := Vector2(86.0, 104.0)
		var wire_col := Color(frame_col.r, frame_col.g, frame_col.b, 0.58)
		var fill_col := Color(frame_col.r, frame_col.g, frame_col.b, 0.12)

		# Tri-wing silhouette (front/isometric TIE Phantom signature)
		var top_wing := PackedVector2Array([
			sc + Vector2(-9.0, -14.0),
			sc + Vector2(0.0, -56.0),
			sc + Vector2(9.0, -14.0),
		])
		var port_wing := PackedVector2Array([
			sc + Vector2(-14.0, 2.0),
			sc + Vector2(-56.0, 34.0),
			sc + Vector2(-6.0, 16.0),
		])
		var stbd_wing := PackedVector2Array([
			sc + Vector2(14.0, 2.0),
			sc + Vector2(56.0, 34.0),
			sc + Vector2(6.0, 16.0),
		])

		for wing in [top_wing, port_wing, stbd_wing]:
			draw_colored_polygon(wing, fill_col)
			var outline := PackedVector2Array(wing)
			outline.append(wing[0])
			draw_polyline(outline, wire_col, 1.3, true)

		# Central cockpit pod hexagon
		var pod := PackedVector2Array()
		for i in range(6):
			var a: float = (float(i) / 6.0) * TAU + PI / 6.0
			pod.append(sc + Vector2(cos(a) * 16.0, sin(a) * 16.0))
		draw_colored_polygon(pod, Color(frame_col.r, frame_col.g, frame_col.b, 0.22))
		pod.append(pod[0])
		draw_polyline(pod, label_col, 1.4, true)
		draw_arc(sc, 7.0, 0.0, TAU, 16, wire_col, 1.0, true)

		# 5 Cannon positions matching GameConfig.CANNON_LABELS: TOP, PORT, STBD, CHIN-L, CHIN-R
		var cannon_pts: Array[Vector2] = [
			sc + Vector2(0.0, -56.0),    # 0: TOP
			sc + Vector2(-56.0, 34.0),   # 1: PORT
			sc + Vector2(56.0, 34.0),    # 2: STBD
			sc + Vector2(-17.0, 24.0),   # 3: CHIN-L
			sc + Vector2(17.0, 24.0),    # 4: CHIN-R
		]
		var label_offsets: Array[Vector2] = [
			Vector2(-10.0, -9.0),
			Vector2(-20.0, 14.0),
			Vector2(-6.0, 14.0),
			Vector2(-24.0, 32.0),
			Vector2(-8.0, 32.0),
		]

		for i in range(5):
			var p: Vector2 = cannon_pts[i]
			var h: float = cannon_heat[i]
			var idle_col := Color(0.24, 0.56, 0.36, 0.85)
			var hot_col := Color(0.28, 1.0, 0.45, 1.0)
			var col: Color = idle_col.lerp(hot_col, h)

			if h > 0.05:
				draw_circle(p, 7.5 + h * 4.5, Color(0.20, 1.0, 0.42, h * 0.35))
				draw_line(p, p + Vector2(0.0, -10.0 - h * 8.0), Color(0.55, 1.0, 0.68, h * 0.9), 1.8)

			draw_circle(p, 3.6 + h * 1.4, col)
			draw_arc(p, 5.5, 0.0, TAU, 16, col, 1.1, true)
			var lbl: String = GameConfig.CANNON_LABELS[i]
			draw_string(font, p + label_offsets[i], lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, label_col.lerp(Color(0.55, 1.0, 0.68), h))

	func _draw_segmented_bar(rect: Rect2, frac: float, segs: int, fill_col: Color) -> void:
		draw_rect(rect, Color(0.04, 0.06, 0.06, 0.9), true)
		draw_rect(rect, Color(fill_col.r, fill_col.g, fill_col.b, 0.42), false, 1.0)
		var gap: float = 2.0
		var inner_w: float = rect.size.x - 4.0
		var seg_w: float = (inner_w - gap * float(segs - 1)) / float(segs)
		var active_segs: int = int(roundf(clampf(frac, 0.0, 1.0) * float(segs)))
		for i in range(segs):
			var sx: float = rect.position.x + 2.0 + float(i) * (seg_w + gap)
			var s_rect := Rect2(sx, rect.position.y + 2.0, seg_w, rect.size.y - 4.0)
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


# ==============================================================================
# 3. RIGHT SCREEN: STYGIUM CLOAK CORE & SHIP DIAGNOSTICS MFD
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

		var bg_col: Color = Color(0.010, 0.018, 0.028).lerp(Color(0.008, 0.032, 0.050), c)
		var cyan_main: Color = Color(0.22, 0.78, 1.0).lerp(Color(0.28, 0.98, 1.0), c)
		var frame_col: Color = Color(0.22, 0.72, 0.96, 0.65).lerp(Color(0.28, 0.98, 1.0, 0.95), c)

		draw_rect(Rect2(Vector2.ZERO, size), bg_col, true)
		for y_px in range(0, int(size.y), 4):
			draw_line(Vector2(0.0, float(y_px)), Vector2(size.x, float(y_px)), Color(0.0, 0.0, 0.0, 0.20), 1.0)

		draw_rect(Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0), frame_col, false, 1.5)

		# Header bar
		draw_rect(Rect2(6.0, 6.0, size.x - 12.0, 18.0), Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.15), true)
		draw_string(font, Vector2(12.0, 19.0), "STYGIUM // DIAG", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.74, 0.94, 1.0))

		# Cloak status badge
		var status_txt: String
		var status_col: Color
		if engaged:
			status_txt = "CLOAK ENGAGED"
			status_col = Color(0.28, 1.0, 1.0)
		elif cloak_energy >= 0.25:
			status_txt = "CLOAK READY"
			status_col = Color(0.45, 0.86, 1.0)
		else:
			status_txt = "RECHARGING"
			status_col = Color(1.0, 0.64, 0.18)

		var badge := Rect2(196.0, 8.0, 114.0, 14.0)
		var badge_pulse: float = (0.72 + 0.28 * sin(elapsed * 8.0)) if engaged else 0.85
		draw_rect(badge, Color(status_col.r, status_col.g, status_col.b, 0.18 * badge_pulse), true)
		draw_rect(badge, Color(status_col.r, status_col.g, status_col.b, 0.85), false, 1.0)
		draw_string(font, Vector2(204.0, 19.0), status_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, status_col)

		# Animated Stygium Crystal Harmonic Waveform Box
		var wave_rect := Rect2(10.0, 29.0, 300.0, 58.0)
		draw_rect(wave_rect, Color(0.006, 0.014, 0.024, 0.92), true)
		draw_rect(wave_rect, Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.42), false, 1.0)

		# Scope grid inside waveform box
		var mid_y: float = wave_rect.position.y + wave_rect.size.y * 0.5
		draw_line(Vector2(wave_rect.position.x, mid_y), Vector2(wave_rect.end.x, mid_y), Color(0.18, 0.64, 0.82, 0.22), 1.0)
		for gx in range(1, 6):
			var vx: float = wave_rect.position.x + wave_rect.size.x * (float(gx) / 6.0)
			draw_line(Vector2(vx, wave_rect.position.y), Vector2(vx, wave_rect.end.y), Color(0.18, 0.64, 0.82, 0.16), 1.0)

		# Layered Stygium crystal harmonic sine waves
		var samples: int = 64
		var pts_primary := PackedVector2Array()
		var pts_harmonic := PackedVector2Array()
		var speed_mult: float = lerpf(2.8, 10.5, c)
		var amp_scale: float = lerpf(8.5, 21.0, c) * (0.35 + 0.65 * cloak_energy)
		var freq: float = lerpf(0.048, 0.092, c)

		for i in range(samples + 1):
			var t: float = float(i) / float(samples)
			var px: float = wave_rect.position.x + 3.0 + t * (wave_rect.size.x - 6.0)
			var env: float = sin(t * PI)
			var y1: float = (
				sin(px * freq + elapsed * speed_mult) * 0.68
				+ sin(px * freq * 2.35 - elapsed * speed_mult * 1.45) * 0.32
			) * amp_scale * env
			var y2: float = (
				cos(px * freq * 1.5 - elapsed * speed_mult * 0.85) * 0.55
				+ sin(px * freq * 3.1 + elapsed * speed_mult * 1.9) * 0.25
			) * amp_scale * 0.65 * env
			pts_primary.append(Vector2(px, mid_y + y1))
			pts_harmonic.append(Vector2(px, mid_y + y2))

		draw_polyline(pts_harmonic, Color(0.14, 0.66, 0.92, 0.55 + c * 0.30), 1.3, true)
		draw_polyline(pts_primary, Color(0.22, 0.94, 1.0, 0.45 + c * 0.35), 3.2, true)
		draw_polyline(pts_primary, Color(0.75, 1.0, 1.0, 0.95), 1.4, true)

		var freq_val: float = lerpf(1.42, 4.86, c) + sin(elapsed * 3.0) * 0.04
		draw_string(font, Vector2(16.0, 41.0), "CRYSTAL %.2f THz" % freq_val, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.55, 0.92, 1.0, 0.85))
		if engaged:
			draw_string(font, Vector2(238.0, 41.0), "PHASE LOCK", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.42, 1.0, 1.0))

		# Cloak Charge Bar
		draw_string(font, Vector2(12.0, 102.0), "STYGIUM CHARGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.74, 0.94, 1.0))
		draw_string(font, Vector2(276.0, 102.0), "%3d%%" % int(roundf(cloak_energy * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, cyan_main)
		_draw_bar(Rect2(10.0, 106.0, 300.0, 13.0), cloak_energy, 18, cyan_main)

		# Deflector Shields Bar
		draw_string(font, Vector2(12.0, 134.0), "DEFLECTOR SHIELDS", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.68, 0.88, 1.0))
		var sh_col := Color(0.30, 0.74, 1.0)
		draw_string(font, Vector2(276.0, 134.0), "%3d%%" % int(roundf(shields * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, sh_col)
		_draw_bar(Rect2(10.0, 138.0, 300.0, 11.0), shields, 18, sh_col)

		# Hull Integrity Bar
		draw_string(font, Vector2(12.0, 163.0), "HULL INTEGRITY", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.82, 0.92, 0.86))
		var hull_col: Color = Color(0.28, 0.96, 0.52)
		if hull < 0.30:
			hull_col = Color(1.0, 0.24, 0.18)
		elif hull < 0.60:
			hull_col = Color(1.0, 0.72, 0.20)
		draw_string(font, Vector2(276.0, 163.0), "%3d%%" % int(roundf(hull * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, hull_col)
		_draw_bar(Rect2(10.0, 167.0, 300.0, 11.0), hull, 18, hull_col)

		# Bottom footer: Wave & Score
		draw_rect(Rect2(6.0, 181.0, size.x - 12.0, 13.0), Color(cyan_main.r, cyan_main.g, cyan_main.b, 0.12), true)
		draw_string(font, Vector2(12.0, 191.0), "WAVE %02d" % maxi(wave, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.76, 0.32))
		draw_string(font, Vector2(198.0, 191.0), "SCORE %07d" % maxi(score, 0), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.75, 0.98, 1.0))

		if hit_flash > 0.05:
			draw_rect(Rect2(2.0, 2.0, size.x - 4.0, size.y - 4.0), Color(1.0, 0.16, 0.12, hit_flash * 0.75), false, 3.0)

	func _draw_bar(rect: Rect2, frac: float, segs: int, fill_col: Color) -> void:
		draw_rect(rect, Color(0.03, 0.05, 0.07, 0.92), true)
		draw_rect(rect, Color(fill_col.r, fill_col.g, fill_col.b, 0.42), false, 1.0)
		var gap: float = 2.0
		var inner_w: float = rect.size.x - 4.0
		var seg_w: float = (inner_w - gap * float(segs - 1)) / float(segs)
		var active_segs: int = int(roundf(clampf(frac, 0.0, 1.0) * float(segs)))
		for i in range(segs):
			var sx: float = rect.position.x + 2.0 + float(i) * (seg_w + gap)
			var s_rect := Rect2(sx, rect.position.y + 2.0, seg_w, rect.size.y - 4.0)
			if i < active_segs:
				draw_rect(s_rect, fill_col, true)
			else:
				draw_rect(s_rect, Color(fill_col.r, fill_col.g, fill_col.b, 0.14), true)
