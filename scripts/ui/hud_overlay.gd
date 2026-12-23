class_name HudOverlay
extends CanvasLayer

signal launch_requested()

const COL_IMPERIAL_WHITE := Color(0.88, 0.94, 0.99, 0.92)
const COL_IMPERIAL_DIM := Color(0.55, 0.68, 0.80, 0.78)
const COL_CLOAK_CYAN := Color(0.22, 0.90, 1.00, 1.0)
const COL_LASER_GREEN := Color(0.20, 1.00, 0.46, 1.0)
const COL_ALERT_ORANGE := Color(1.00, 0.38, 0.22, 1.0)
const COL_MASKED_AMBER := Color(1.00, 0.78, 0.28, 1.0)
const COL_SHIELD_CYAN := Color(0.26, 0.86, 1.00, 1.0)
const COL_KILL_CRIMSON := Color(1.00, 0.26, 0.26, 1.0)
const COL_AMBUSH_GOLD := Color(1.00, 0.84, 0.26, 1.0)
const COL_PANEL_BG := Color(0.02, 0.04, 0.07, 0.62)
const COL_PANEL_BORDER := Color(0.26, 0.64, 0.88, 0.38)

var _draw_layer: Control
var _splash_root: Control
var _launch_button: Button

var _snapshot: Dictionary = {}
var _started: bool = false
var _time: float = 0.0

## Hit marker animation state
var _hit_timer: float = 0.0
var _hit_duration: float = 0.20
var _hit_destroyed: bool = false
var _hit_shield: bool = false

## Center-upper callout banner state
var _banner_title: String = ""
var _banner_subtitle: String = ""
var _banner_color: Color = COL_CLOAK_CYAN
var _banner_timer: float = 0.0
var _banner_duration: float = 2.65


func _ready() -> void:
	layer = 10
	_build_hud_canvas()
	_build_launch_splash()


func _process(delta: float) -> void:
	_time += delta
	if _hit_timer > 0.0:
		_hit_timer = maxf(0.0, _hit_timer - delta)
	if _banner_timer > 0.0:
		_banner_timer = maxf(0.0, _banner_timer - delta)

	if _draw_layer != null:
		_draw_layer.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if _started:
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			if key_ev.keycode == KEY_SPACE or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER:
				get_viewport().set_input_as_handled()
				_trigger_launch()


func update_hud(snapshot: Dictionary) -> void:
	_snapshot = snapshot
	var is_started: bool = bool(snapshot.get("started", false))
	if is_started != _started:
		_started = is_started
		if _splash_root != null:
			_splash_root.visible = not _started


func trigger_hit_marker(destroyed: bool, shield_hit: bool) -> void:
	_hit_destroyed = destroyed
	_hit_shield = shield_hit
	_hit_duration = 0.40 if destroyed else 0.19
	_hit_timer = _hit_duration


func show_banner(title: String, subtitle: String, color: Color) -> void:
	_banner_title = title
	_banner_subtitle = subtitle
	_banner_color = color
	_banner_duration = 2.75
	_banner_timer = _banner_duration


func _build_hud_canvas() -> void:
	_draw_layer = Control.new()
	_draw_layer.name = "ImperialHudCanvas"
	_draw_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_draw_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_layer.draw.connect(_on_hud_draw)
	add_child(_draw_layer)


func _build_launch_splash() -> void:
	_splash_root = Control.new()
	_splash_root.name = "LaunchSplash"
	_splash_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_splash_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_splash_root)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.01, 0.02, 0.04, 0.54)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_splash_root.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_splash_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640.0, 0.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.02, 0.045, 0.08, 0.88)
	panel_style.border_color = Color(0.22, 0.86, 1.0, 0.65)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(6)
	panel_style.content_margin_left = 36.0
	panel_style.content_margin_right = 36.0
	panel_style.content_margin_top = 30.0
	panel_style.content_margin_bottom = 30.0
	panel_style.shadow_color = Color(0.0, 0.65, 0.95, 0.20)
	panel_style.shadow_size = 24
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var tag := Label.new()
	tag.text = "IMPERIAL SPECIAL WEAPONS DIVISION  //  PROJECT PHANTOM"
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override("font_size", 12)
	tag.add_theme_color_override("font_color", Color(0.28, 0.88, 1.0, 0.92))
	vbox.add_child(tag)

	var title := Label.new()
	title.text = "TIE/ph PHANTOM"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color(0.94, 0.98, 1.0, 1.0))
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "STYGIUM-CRYSTAL STEALTH STARFIGHTER  •  LIVE COMBAT RANGE"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", Color(0.68, 0.82, 0.92, 0.90))
	vbox.add_child(subtitle)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	var chips := HBoxContainer.new()
	chips.alignment = BoxContainer.ALIGNMENT_CENTER
	chips.add_theme_constant_override("separation", 18)
	vbox.add_child(chips)

	var specs: Array[Array] = [
		["5-CANNON ARRAY", COL_LASER_GREEN],
		["STYGIUM CLOAK", COL_CLOAK_CYAN],
		["LEAD-AIM OPTICS", COL_AMBUSH_GOLD],
	]
	for spec: Array in specs:
		var chip := Label.new()
		chip.text = "[ %s ]" % str(spec[0])
		chip.add_theme_font_size_override("font_size", 12)
		chip.add_theme_color_override("font_color", spec[1] as Color)
		chips.add_child(chip)

	var controls_label := Label.new()
	controls_label.text = (
		"MOUSE: Steer   •   W / S: Throttle   •   A / D: Roll   •   SHIFT: Ion Boost\n"
		+ "LMB / SPACE: Lasers   •   F: Fire Mode   •   B / RMB: Cloak   •   G: Gear   •   E: Board / Exit   •   C: Camera"
	)
	controls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls_label.add_theme_font_size_override("font_size", 13)
	controls_label.add_theme_color_override("font_color", Color(0.76, 0.86, 0.94, 0.88))
	vbox.add_child(controls_label)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 6.0)
	vbox.add_child(spacer)

	_launch_button = Button.new()
	_launch_button.text = "LAUNCH TIE/ph PHANTOM"
	_launch_button.custom_minimum_size = Vector2(360.0, 52.0)
	_launch_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_launch_button.add_theme_font_size_override("font_size", 18)
	_launch_button.add_theme_color_override("font_color", Color(0.95, 1.0, 0.97, 1.0))
	_launch_button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))

	var btn_normal := StyleBoxFlat.new()
	btn_normal.bg_color = Color(0.06, 0.36, 0.24, 0.92)
	btn_normal.border_color = Color(0.24, 1.0, 0.54, 0.92)
	btn_normal.set_border_width_all(2)
	btn_normal.set_corner_radius_all(4)
	_launch_button.add_theme_stylebox_override("normal", btn_normal)

	var btn_hover := StyleBoxFlat.new()
	btn_hover.bg_color = Color(0.10, 0.52, 0.34, 0.98)
	btn_hover.border_color = Color(0.48, 1.0, 0.72, 1.0)
	btn_hover.set_border_width_all(2)
	btn_hover.set_corner_radius_all(4)
	_launch_button.add_theme_stylebox_override("hover", btn_hover)

	var btn_pressed := StyleBoxFlat.new()
	btn_pressed.bg_color = Color(0.05, 0.26, 0.18, 1.0)
	btn_pressed.border_color = Color(0.22, 0.90, 1.0, 1.0)
	btn_pressed.set_border_width_all(2)
	btn_pressed.set_corner_radius_all(4)
	_launch_button.add_theme_stylebox_override("pressed", btn_pressed)

	_launch_button.pressed.connect(_trigger_launch)
	vbox.add_child(_launch_button)

	var hint := Label.new()
	hint.text = "CLICK OR PRESS [SPACE / ENTER] TO ENGAGE TWIN-ION ENGINES"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.50, 0.68, 0.80, 0.82))
	vbox.add_child(hint)


func _trigger_launch() -> void:
	if _started:
		return
	launch_requested.emit()


func _on_hud_draw() -> void:
	if not _started:
		return

	var c: Control = _draw_layer
	var vp: Vector2 = c.get_viewport_rect().size
	if vp.x < 10.0 or vp.y < 10.0:
		return

	var font: Font = ThemeDB.fallback_font
	var player_mode: int = int(_snapshot.get("player_mode", GameConfig.PlayerMode.FLIGHT))
	var camera_mode: int = int(_snapshot.get("camera_mode", GameConfig.CameraMode.COCKPIT))
	var gear_deployed: bool = bool(_snapshot.get("gear_deployed", false))
	var is_landed: bool = bool(_snapshot.get("is_landed", false)) or (player_mode == GameConfig.PlayerMode.LANDED)
	var in_approach: bool = bool(_snapshot.get("in_approach", false))
	var in_hangar: bool = bool(_snapshot.get("in_hangar", false))
	var altitude_above_deck: float = float(_snapshot.get("altitude_above_deck", 0.0))
	var can_board_ship: bool = bool(_snapshot.get("can_board_ship", false))
	var mouse_captured: bool = bool(_snapshot.get("mouse_captured", true))

	# ON-FOOT / BOARDING ELEVATOR TRANSITION MODES:
	# Hide all flight reticles, target brackets, and corner flight panels.
	if (
		player_mode == GameConfig.PlayerMode.ON_FOOT
		or player_mode == GameConfig.PlayerMode.BOARDING_EXIT
		or player_mode == GameConfig.PlayerMode.BOARDING_ENTER
	):
		if _banner_timer > 0.0 and not _banner_title.is_empty():
			_draw_banner(c, vp, font)
		_draw_on_foot_hud(c, vp, font, player_mode, can_board_ship, mouse_captured)
		return

	var is_cockpit: bool = (camera_mode == GameConfig.CameraMode.COCKPIT)
	var cloak_amount: float = clampf(float(_snapshot.get("cloak_amount", 0.0)), 0.0, 1.0)
	var ambush_window: float = maxf(0.0, float(_snapshot.get("ambush_window", 0.0)))

	# 1. Active Stygium Cloak edge shimmer & status badge
	if cloak_amount > 0.05:
		_draw_cloak_shimmer(c, vp, font, cloak_amount)
	elif ambush_window > 0.05:
		_draw_ambush_badge(c, vp, font, ambush_window)

	# 2. Dynamic target brackets, off-screen chevrons, locked lead-aim pip & Orbital Station marker
	_draw_targets_and_lock(c, vp, font, cloak_amount)
	if not in_hangar:
		_draw_station_waypoint(c, vp, font, in_approach)

	# 3. Holographic canopy boresight cross & Squadrons virtual-stick ring (hidden when landed)
	_draw_aim_reticle(c, vp, cloak_amount, is_landed, mouse_captured)

	# 4. Crisp hit-marker X flashes
	if _hit_timer > 0.0:
		_draw_hit_marker(c, vp)

	# 5. Center-upper animated kill / ambush / wave banners
	if _banner_timer > 0.0 and not _banner_title.is_empty():
		_draw_banner(c, vp, font)

	# 6. Contextual landing & hangar approach prompts
	_draw_landing_prompts(c, vp, font, is_landed, in_approach, gear_deployed)

	# 7. Collapsible [H] Controls legend (always accessible, starts collapsed)
	_draw_top_right_controls(c, vp, font)

	# 8. 2D floating corner telemetry panels ONLY in 3rd Person / Orbit modes.
	# In COCKPIT mode all telemetry is rendered diegetically on 3D cockpit MFDs & canopy strip!
	if not is_cockpit:
		_draw_top_left_telemetry(c, font)
		_draw_bottom_left_flight(c, vp, font, gear_deployed, is_landed, altitude_above_deck)
		_draw_bottom_right_stealth(c, vp, font)


func _draw_cloak_shimmer(c: Control, vp: Vector2, font: Font, cloak_amount: float) -> void:
	var pulse: float = 0.78 + 0.22 * sin(_time * 4.5)
	var base_alpha: float = cloak_amount * pulse

	# Subtle holographic edge glow layers (keeps center completely clear!)
	for i: int in range(4):
		var inset: float = float(i) * 5.0 + 2.0
		var alpha: float = (0.28 - float(i) * 0.065) * base_alpha
		var rect := Rect2(inset, inset, vp.x - inset * 2.0, vp.y - inset * 2.0)
		c.draw_rect(rect, Color(0.20, 0.90, 1.0, alpha), false, 2.0)

	# Animated corner holographic scan-ticks
	var tick_col := Color(0.32, 0.95, 1.0, 0.65 * base_alpha)
	var corner_len: float = 44.0
	var pad: float = 12.0
	var scan_offset: float = fmod(_time * 48.0, 26.0)

	# Top-left & Top-right corner brackets
	c.draw_line(Vector2(pad, pad), Vector2(pad + corner_len, pad), tick_col, 2.0)
	c.draw_line(Vector2(pad, pad), Vector2(pad, pad + corner_len), tick_col, 2.0)
	c.draw_line(Vector2(vp.x - pad, pad), Vector2(vp.x - pad - corner_len, pad), tick_col, 2.0)
	c.draw_line(Vector2(vp.x - pad, pad), Vector2(vp.x - pad, pad + corner_len), tick_col, 2.0)

	# Bottom-left & Bottom-right corner brackets
	c.draw_line(Vector2(pad, vp.y - pad), Vector2(pad + corner_len, vp.y - pad), tick_col, 2.0)
	c.draw_line(Vector2(pad, vp.y - pad), Vector2(pad, vp.y - pad - corner_len), tick_col, 2.0)
	c.draw_line(Vector2(vp.x - pad, vp.y - pad), Vector2(vp.x - pad - corner_len, vp.y - pad), tick_col, 2.0)
	c.draw_line(Vector2(vp.x - pad, vp.y - pad), Vector2(vp.x - pad, vp.y - pad - corner_len), tick_col, 2.0)

	# Sliding vertical holographic tick marks along left/right edges
	for s: int in range(3):
		var y_off: float = vp.y * 0.36 + float(s) * 28.0 + scan_offset
		var edge_a: float = 0.35 * base_alpha
		c.draw_line(Vector2(8.0, y_off), Vector2(16.0, y_off), Color(0.24, 0.92, 1.0, edge_a), 1.5)
		c.draw_line(Vector2(vp.x - 16.0, y_off), Vector2(vp.x - 8.0, y_off), Color(0.24, 0.92, 1.0, edge_a), 1.5)

	# Top-center sleek status badge
	var badge_text: String = "STYGIUM CLOAK ACTIVE — SENSORS MASKED"
	var text_size: Vector2 = font.get_string_size(badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	var badge_w: float = text_size.x + 44.0
	var badge_h: float = 28.0
	var bx: float = (vp.x - badge_w) * 0.5
	var by: float = 18.0
	var badge_rect := Rect2(bx, by, badge_w, badge_h)

	c.draw_rect(badge_rect, Color(0.02, 0.10, 0.16, 0.72 * cloak_amount), true)
	c.draw_rect(badge_rect, Color(0.24, 0.92, 1.0, 0.78 * base_alpha), false, 1.5)

	# Pulsing diamond pip left of text
	var pip_c := Vector2(bx + 14.0, by + badge_h * 0.5)
	_draw_diamond(c, pip_c, 4.5, Color(0.32, 0.98, 1.0, base_alpha), true)

	_draw_text_shadow(
		c,
		font,
		Vector2(bx + 26.0, by + badge_h * 0.5 + font.get_ascent(13) * 0.35),
		badge_text,
		13,
		Color(0.76, 0.98, 1.0, clampf(cloak_amount * 1.15, 0.0, 1.0))
	)


func _draw_ambush_badge(c: Control, vp: Vector2, font: Font, ambush_window: float) -> void:
	var pulse: float = 0.75 + 0.25 * sin(_time * 10.0)
	var badge_text: String = "STYGIUM AMBUSH BONUS ACTIVE  [ %.1fs ]" % ambush_window
	var text_size: Vector2 = font.get_string_size(badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	var badge_w: float = text_size.x + 34.0
	var badge_h: float = 26.0
	var bx: float = (vp.x - badge_w) * 0.5
	var by: float = 18.0
	var rect := Rect2(bx, by, badge_w, badge_h)

	c.draw_rect(rect, Color(0.14, 0.10, 0.02, 0.72), true)
	c.draw_rect(rect, Color(1.0, 0.82, 0.24, 0.85 * pulse), false, 1.5)
	_draw_text_shadow(
		c,
		font,
		Vector2(bx + 17.0, by + badge_h * 0.5 + font.get_ascent(13) * 0.35),
		badge_text,
		13,
		Color(1.0, 0.90, 0.42, 0.98)
	)


func _draw_aim_reticle(
	c: Control,
	vp: Vector2,
	cloak_amount: float,
	is_landed: bool,
	mouse_captured: bool
) -> void:
	var center: Vector2 = vp * 0.5

	if not is_landed:
		var locked_var: Variant = _snapshot.get("locked_target", {})
		var has_lock: bool = locked_var is Dictionary and not (locked_var as Dictionary).is_empty()

		var bore_col: Color = COL_IMPERIAL_WHITE
		if cloak_amount > 0.35:
			bore_col = Color(0.45, 0.95, 1.0, 0.86)
		elif has_lock:
			bore_col = Color(0.55, 1.0, 0.72, 0.90)

		# Small crisp Imperial fixed boresight cross at exact screen center (where lasers converge!)
		var gap: float = 7.0
		var arm: float = 9.0
		c.draw_line(center + Vector2(-gap - arm, 0.0), center + Vector2(-gap, 0.0), bore_col, 1.6)
		c.draw_line(center + Vector2(gap, 0.0), center + Vector2(gap + arm, 0.0), bore_col, 1.6)
		c.draw_line(center + Vector2(0.0, -gap - arm), center + Vector2(0.0, -gap), bore_col, 1.6)
		c.draw_line(center + Vector2(0.0, gap), center + Vector2(0.0, gap + arm), bore_col, 1.6)
		c.draw_circle(center, 1.8, bore_col)

		# Star Wars: Squadrons-style tight bounded virtual flight-stick ring around center
		var stick_radius: float = 64.0
		var ring_col := Color(bore_col.r, bore_col.g, bore_col.b, 0.22)
		c.draw_arc(center, stick_radius, 0.0, TAU, 48, ring_col, 1.1, true)

		var aim_ndc_var: Variant = _snapshot.get("aim_ndc", Vector2.ZERO)
		var aim_ndc: Vector2 = aim_ndc_var if aim_ndc_var is Vector2 else Vector2.ZERO
		var aim_mag: float = aim_ndc.length()

		if aim_mag > 0.02:
			var cursor_pos: Vector2 = center + aim_ndc.limit_length(1.0) * stick_radius
			var tether_alpha: float = clampf(aim_mag * 0.55, 0.12, 0.42)
			var tether_col := Color(bore_col.r, bore_col.g, bore_col.b, tether_alpha)

			var dir: Vector2 = (cursor_pos - center).normalized()
			var line_start: Vector2 = center + dir * (gap + 3.0)
			var line_end: Vector2 = cursor_pos - dir * 5.0
			if line_start.distance_to(line_end) > 3.0:
				c.draw_line(line_start, line_end, tether_col, 1.2)

			var dot_col := Color(bore_col.r, bore_col.g, bore_col.b, clampf(0.45 + aim_mag * 0.50, 0.45, 0.92))
			c.draw_arc(cursor_pos, 4.5, 0.0, TAU, 16, dot_col, 1.4, true)
			c.draw_circle(cursor_pos, 1.8, dot_col)

	# If mouse was freed with ESC, show a clean subtle click-to-resume prompt
	if not mouse_captured:
		var font: Font = ThemeDB.fallback_font
		if font != null:
			var msg := "CURSOR FREE  —  CLICK VIEWPORT TO RESUME FLIGHT"
			var mw: float = font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			var pill := Rect2(center.x - (mw + 28.0) * 0.5, center.y + 84.0, mw + 28.0, 26.0)
			c.draw_rect(pill, Color(0.02, 0.05, 0.09, 0.85), true)
			c.draw_rect(pill, COL_CLOAK_CYAN, false, 1.2)
			_draw_text_shadow(c, font, Vector2(pill.position.x + 14.0, pill.position.y + 18.0), msg, 13, COL_IMPERIAL_WHITE)


func _draw_station_waypoint(c: Control, vp: Vector2, font: Font, in_approach: bool) -> void:
	var station_dist: float = maxf(0.0, float(_snapshot.get("station_distance", 0.0)))
	if station_dist <= 0.5:
		return

	var station_in_front: bool = bool(_snapshot.get("station_in_front", false))
	var sp_var: Variant = _snapshot.get("station_screen_pos", Vector2(-9999.0, -9999.0))
	var screen_pos: Vector2 = sp_var if sp_var is Vector2 else Vector2(-9999.0, -9999.0)

	var center: Vector2 = vp * 0.5
	var margin: float = 34.0
	var on_screen: bool = (
		station_in_front
		and screen_pos.x >= margin
		and screen_pos.x <= vp.x - margin
		and screen_pos.y >= margin
		and screen_pos.y <= vp.y - margin
	)

	var pulse: float = 0.78 + 0.22 * sin(_time * 4.2)
	var col: Color = COL_CLOAK_CYAN
	if in_approach:
		col = COL_CLOAK_CYAN.lerp(Color(0.42, 1.0, 0.84, 1.0), 0.35 + 0.25 * sin(_time * 6.0))

	if on_screen:
		var outer_r: float = 11.5 + sin(_time * 4.0) * 1.1
		var inner_r: float = 5.0
		var stroke_col := Color(col.r, col.g, col.b, 0.92 * pulse)
		var fill_col := Color(col.r, col.g, col.b, 0.22 * pulse)

		_draw_diamond(c, screen_pos, outer_r, fill_col, true)
		_draw_diamond(c, screen_pos, outer_r, stroke_col, false, 1.6)
		_draw_diamond(c, screen_pos, inner_r, Color(0.75, 0.98, 1.0, 0.90), false, 1.2)
		c.draw_circle(screen_pos, 1.8, Color(0.85, 1.0, 1.0, 0.95))

		# Subtle Imperial side ticks
		c.draw_line(screen_pos + Vector2(-outer_r - 7.0, 0.0), screen_pos + Vector2(-outer_r - 2.0, 0.0), stroke_col, 1.3)
		c.draw_line(screen_pos + Vector2(outer_r + 2.0, 0.0), screen_pos + Vector2(outer_r + 7.0, 0.0), stroke_col, 1.3)

		var title_text: String = "ORBITAL STATION / HANGAR BAY"
		var title_w: float = font.get_string_size(title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		_draw_text_shadow(
			c,
			font,
			Vector2(screen_pos.x - title_w * 0.5, screen_pos.y - outer_r - 7.0),
			title_text,
			10,
			Color(col.r, col.g, col.b, 0.92)
		)

		var dist_text: String = "%dm" % int(roundf(station_dist))
		var dist_w: float = font.get_string_size(dist_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		_draw_text_shadow(
			c,
			font,
			Vector2(screen_pos.x - dist_w * 0.5, screen_pos.y + outer_r + 14.0),
			dist_text,
			11,
			COL_IMPERIAL_WHITE
		)
	else:
		var dir: Vector2 = screen_pos - center
		if not station_in_front:
			dir = -dir
		if dir.length_squared() < 0.001:
			dir = Vector2(0.0, -1.0)
		else:
			dir = dir.normalized()

		var rx: float = vp.x * 0.44
		var ry: float = vp.y * 0.41
		var edge_pos := Vector2(center.x + dir.x * rx, center.y + dir.y * ry)
		var stroke_col := Color(col.r, col.g, col.b, 0.88 * pulse)

		_draw_diamond(c, edge_pos, 7.5, Color(col.r, col.g, col.b, 0.25), true)
		_draw_diamond(c, edge_pos, 7.5, stroke_col, false, 1.5)
		c.draw_line(edge_pos + dir * 7.5, edge_pos + dir * 13.5, stroke_col, 1.6)

		var edge_label: String = "HANGAR %dm" % int(roundf(station_dist))
		var lw: float = font.get_string_size(edge_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var label_pos: Vector2 = edge_pos - dir * 20.0 - Vector2(lw * 0.5, -3.5)
		_draw_text_shadow(c, font, label_pos, edge_label, 10, stroke_col)


func _draw_landing_prompts(
	c: Control,
	vp: Vector2,
	font: Font,
	is_landed: bool,
	in_approach: bool,
	gear_deployed: bool
) -> void:
	var prompt_text: String = ""
	var accent: Color = COL_CLOAK_CYAN
	var bg_col := Color(0.015, 0.045, 0.08, 0.80)

	if is_landed:
		prompt_text = "[E] EXIT VIA ELEVATOR HATCH   •   [G / SPACE] TAKE OFF"
		accent = COL_CLOAK_CYAN
	elif in_approach and not gear_deployed:
		prompt_text = "HANGAR APPROACH — PRESS [G] TO DEPLOY LANDING GEAR"
		accent = COL_MASKED_AMBER
		bg_col = Color(0.09, 0.06, 0.015, 0.78)
	else:
		return

	var pulse: float = 0.76 + 0.24 * sin(_time * 4.8)
	var font_size: int = 13
	var text_w: float = font.get_string_size(prompt_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pill_w: float = text_w + 42.0
	var pill_h: float = 30.0
	var x: float = (vp.x - pill_w) * 0.5
	var y: float = vp.y - 68.0
	var rect := Rect2(x, y, pill_w, pill_h)

	c.draw_rect(rect, bg_col, true)
	c.draw_rect(rect, Color(accent.r, accent.g, accent.b, 0.68 * pulse), false, 1.3)

	# Crisp Imperial corner ticks
	var tick: float = 7.0
	var bright := Color(accent.r, accent.g, accent.b, 0.96 * pulse)
	var p: Vector2 = rect.position
	var e: Vector2 = rect.end
	c.draw_line(p, p + Vector2(tick, 0.0), bright, 1.8)
	c.draw_line(p, p + Vector2(0.0, tick), bright, 1.8)
	c.draw_line(Vector2(e.x, p.y), Vector2(e.x - tick, p.y), bright, 1.8)
	c.draw_line(Vector2(e.x, p.y), Vector2(e.x, p.y + tick), bright, 1.8)
	c.draw_line(Vector2(p.x, e.y), Vector2(p.x + tick, e.y), bright, 1.8)
	c.draw_line(Vector2(p.x, e.y), Vector2(p.x, e.y - tick), bright, 1.8)
	c.draw_line(e, e + Vector2(-tick, 0.0), bright, 1.8)
	c.draw_line(e, e + Vector2(0.0, -tick), bright, 1.8)

	_draw_text_shadow(
		c,
		font,
		Vector2(x + 21.0, y + pill_h * 0.5 + font.get_ascent(font_size) * 0.36),
		prompt_text,
		font_size,
		Color(0.92, 0.98, 1.0, 0.98) if is_landed else Color(1.0, 0.88, 0.45, 0.98)
	)


func _draw_on_foot_hud(
	c: Control,
	vp: Vector2,
	font: Font,
	player_mode: int,
	can_board_ship: bool,
	mouse_captured: bool
) -> void:
	var center: Vector2 = vp * 0.5
	var is_boarding: bool = (
		player_mode == GameConfig.PlayerMode.BOARDING_EXIT
		or player_mode == GameConfig.PlayerMode.BOARDING_ENTER
	)

	# 1. Tiny subtle center dot (3px) when walking on foot
	if not is_boarding:
		c.draw_arc(center, 3.6, 0.0, TAU, 16, Color(0.0, 0.0, 0.0, 0.52), 1.4, true)
		c.draw_circle(center, 3.0, Color(0.92, 0.97, 1.0, 0.86))

	# 2. Contextual boarding transition status or elevator interaction prompt
	if is_boarding:
		var pulse: float = 0.72 + 0.28 * sin(_time * 6.5)
		var status_text: String = "VENTRAL ELEVATOR HATCH ACTIVE..."
		var tw: float = font.get_string_size(status_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var pill_w: float = tw + 44.0
		var pill_h: float = 28.0
		var rect := Rect2(center.x - pill_w * 0.5, center.y + 46.0, pill_w, pill_h)

		c.draw_rect(rect, Color(0.015, 0.05, 0.09, 0.80), true)
		c.draw_rect(rect, Color(COL_CLOAK_CYAN.r, COL_CLOAK_CYAN.g, COL_CLOAK_CYAN.b, 0.72 * pulse), false, 1.3)
		_draw_diamond(c, Vector2(rect.position.x + 14.0, rect.position.y + pill_h * 0.5), 4.0, Color(COL_CLOAK_CYAN.r, COL_CLOAK_CYAN.g, COL_CLOAK_CYAN.b, pulse), true)
		_draw_text_shadow(
			c,
			font,
			Vector2(rect.position.x + 26.0, rect.position.y + pill_h * 0.5 + font.get_ascent(13) * 0.36),
			status_text,
			13,
			Color(0.82, 0.97, 1.0, 0.96)
		)
	elif can_board_ship:
		var pulse: float = 0.78 + 0.22 * sin(_time * 5.2)
		var board_text: String = "[E] BOARD TIE/ph PHANTOM — ELEVATOR HATCH"
		var tw: float = font.get_string_size(board_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var pill_w: float = tw + 46.0
		var pill_h: float = 34.0
		var rect := Rect2(center.x - pill_w * 0.5, center.y + 44.0, pill_w, pill_h)

		# Subtle outer Imperial glow + dark translucent body
		c.draw_rect(rect.grow(2.0), Color(0.18, 0.86, 1.0, 0.14 * pulse), false, 3.0)
		c.draw_rect(rect, Color(0.015, 0.06, 0.10, 0.86), true)
		c.draw_rect(rect, Color(COL_CLOAK_CYAN.r, COL_CLOAK_CYAN.g, COL_CLOAK_CYAN.b, 0.85 * pulse), false, 1.5)

		var tick: float = 8.0
		var bright := Color(0.45, 0.98, 1.0, pulse)
		var p: Vector2 = rect.position
		var e: Vector2 = rect.end
		c.draw_line(p, p + Vector2(tick, 0.0), bright, 2.0)
		c.draw_line(p, p + Vector2(0.0, tick), bright, 2.0)
		c.draw_line(Vector2(e.x, p.y), Vector2(e.x - tick, p.y), bright, 2.0)
		c.draw_line(Vector2(e.x, p.y), Vector2(e.x, p.y + tick), bright, 2.0)
		c.draw_line(Vector2(p.x, e.y), Vector2(p.x + tick, e.y), bright, 2.0)
		c.draw_line(Vector2(p.x, e.y), Vector2(p.x, e.y - tick), bright, 2.0)
		c.draw_line(e, e + Vector2(-tick, 0.0), bright, 2.0)
		c.draw_line(e, e + Vector2(0.0, -tick), bright, 2.0)

		_draw_text_shadow(
			c,
			font,
			Vector2(rect.position.x + 23.0, rect.position.y + pill_h * 0.5 + font.get_ascent(14) * 0.36),
			board_text,
			14,
			Color(0.88, 0.99, 1.0, 1.0)
		)

	# 3. Free-cursor prompt if mouse is unlocked
	if not mouse_captured:
		var msg := "CURSOR FREE  —  CLICK VIEWPORT TO RESUME PILOT CONTROLS"
		var mw: float = font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var pill := Rect2(center.x - (mw + 28.0) * 0.5, center.y + 94.0, mw + 28.0, 26.0)
		c.draw_rect(pill, Color(0.02, 0.05, 0.09, 0.85), true)
		c.draw_rect(pill, COL_CLOAK_CYAN, false, 1.2)
		_draw_text_shadow(c, font, Vector2(pill.position.x + 14.0, pill.position.y + 18.0), msg, 13, COL_IMPERIAL_WHITE)

	# 4. Minimal bottom-center on-foot hint strip
	var hint_text: String = "[WASD] Walk  •  [SHIFT] Sprint  •  [SPACE] Jump  •  [E] Board Ship  •  [ESC] Free Cursor"
	var hw: float = font.get_string_size(hint_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var bar_w: float = hw + 32.0
	var bar_h: float = 26.0
	var bar_rect := Rect2((vp.x - bar_w) * 0.5, vp.y - bar_h - 18.0, bar_w, bar_h)
	c.draw_rect(bar_rect, Color(0.015, 0.035, 0.06, 0.70), true)
	c.draw_rect(bar_rect, Color(0.26, 0.64, 0.88, 0.34), false, 1.0)
	_draw_text_shadow(
		c,
		font,
		Vector2(bar_rect.position.x + 16.0, bar_rect.position.y + bar_h * 0.5 + font.get_ascent(12) * 0.36),
		hint_text,
		12,
		Color(0.80, 0.90, 0.97, 0.90)
	)


func _draw_targets_and_lock(c: Control, vp: Vector2, font: Font, cloak_amount: float) -> void:
	var targets_var: Variant = _snapshot.get("targets", [])
	var targets: Array = targets_var if targets_var is Array else []
	var locked_var: Variant = _snapshot.get("locked_target", {})
	var locked: Dictionary = locked_var if locked_var is Dictionary else {}
	var locked_id: Variant = locked.get("id", null)
	var locked_name: String = str(locked.get("name", ""))

	var center: Vector2 = vp * 0.5
	var margin: float = 28.0
	var ellipse_rx: float = vp.x * 0.44
	var ellipse_ry: float = vp.y * 0.41

	for entry: Variant in targets:
		if not (entry is Dictionary):
			continue
		var t: Dictionary = entry as Dictionary

		var in_front: bool = bool(t.get("in_front", true))
		var screen_pos_var: Variant = t.get("screen_pos", Vector2(-9999.0, -9999.0))
		var screen_pos: Vector2 = screen_pos_var if screen_pos_var is Vector2 else Vector2(-9999.0, -9999.0)
		var dist: float = maxf(0.0, float(t.get("distance", 0.0)))
		var t_name: String = str(t.get("name", t.get("label", "TARGET")))
		var t_kind: int = int(t.get("kind", GameConfig.TargetKind.DRONE))

		var is_locked: bool = bool(t.get("is_locked", false))
		if not is_locked and not locked.is_empty():
			if locked_id != null and t.has("id") and t.get("id") == locked_id:
				is_locked = true
			elif not locked_name.is_empty() and t_name == locked_name and absf(dist - float(locked.get("distance", -1.0))) < 1.5:
				is_locked = true

		var default_alerted: bool = cloak_amount < 0.35
		var alerted: bool = bool(t.get("alerted", default_alerted))
		var col: Color
		if t_kind == GameConfig.TargetKind.RING:
			col = Color(0.35, 0.96, 0.78, 0.92)
		elif alerted:
			col = COL_ALERT_ORANGE
		else:
			col = COL_CLOAK_CYAN if cloak_amount > 0.35 else COL_MASKED_AMBER

		var on_screen: bool = (
			in_front
			and screen_pos.x >= margin
			and screen_pos.x <= vp.x - margin
			and screen_pos.y >= margin
			and screen_pos.y <= vp.y - margin
		)

		if on_screen:
			_draw_target_bracket(c, font, t, screen_pos, dist, t_name, col, is_locked)
		else:
			_draw_offscreen_chevron(c, font, center, ellipse_rx, ellipse_ry, screen_pos, in_front, dist, col, is_locked)

	# Draw glowing emerald Lead-Aim Pip for locked target
	if not locked.is_empty() and locked.has("lead_screen_pos"):
		var lead_in_front: bool = bool(locked.get("lead_in_front", locked.get("in_front", true)))
		var lead_valid: bool = bool(locked.get("has_lead", true))
		var lead_pos_var: Variant = locked.get("lead_screen_pos", Vector2.ZERO)
		if lead_in_front and lead_valid and lead_pos_var is Vector2:
			var lead_pos: Vector2 = lead_pos_var as Vector2
			if lead_pos.x >= -30.0 and lead_pos.x <= vp.x + 30.0 and lead_pos.y >= -30.0 and lead_pos.y <= vp.y + 30.0:
				var locked_pos_var: Variant = locked.get("screen_pos", Vector2.ZERO)
				var locked_in_front: bool = bool(locked.get("in_front", true))
				if locked_in_front and locked_pos_var is Vector2:
					var locked_pos: Vector2 = locked_pos_var as Vector2
					if locked_pos.distance_to(lead_pos) > 10.0:
						_draw_dashed(
							c,
							locked_pos,
							lead_pos,
							Color(0.22, 1.0, 0.52, 0.42),
							1.2,
							5.0,
							5.0
						)

				var align_dist: float = lead_pos.distance_to(center)
				var on_target: bool = align_dist < 24.0
				var pip_pulse: float = 0.82 + 0.18 * sin(_time * 9.0)
				var pip_col: Color = Color(0.32, 1.0, 0.58, 0.98) if on_target else Color(0.18, 0.96, 0.46, 0.90 * pip_pulse)

				# Outer emerald glow halo
				c.draw_arc(lead_pos, 14.0 if on_target else 12.5, 0.0, TAU, 24, Color(0.18, 1.0, 0.46, 0.25), 4.0, true)
				c.draw_arc(lead_pos, 9.0, 0.0, TAU, 24, pip_col, 1.8 if on_target else 1.5, true)
				c.draw_circle(lead_pos, 2.4, pip_col)

				# 4 tiny cardinal ticks on lead pip
				var tick_in: float = 10.5
				var tick_out: float = 15.0
				c.draw_line(lead_pos + Vector2(-tick_out, 0.0), lead_pos + Vector2(-tick_in, 0.0), pip_col, 1.4)
				c.draw_line(lead_pos + Vector2(tick_in, 0.0), lead_pos + Vector2(tick_out, 0.0), pip_col, 1.4)
				c.draw_line(lead_pos + Vector2(0.0, -tick_out), lead_pos + Vector2(0.0, -tick_in), pip_col, 1.4)
				c.draw_line(lead_pos + Vector2(0.0, tick_in), lead_pos + Vector2(0.0, tick_out), pip_col, 1.4)


func _draw_target_bracket(
	c: Control,
	font: Font,
	t: Dictionary,
	pos: Vector2,
	dist: float,
	t_name: String,
	col: Color,
	is_locked: bool
) -> void:
	var half: float = clampf(4200.0 / maxf(dist, 75.0), 17.0, 36.0)
	if is_locked:
		half = maxf(half, 22.0)

	var corner: float = clampf(half * 0.42, 6.5, 13.0)
	var line_w: float = 2.0 if is_locked else 1.5
	var bcol := Color(col.r, col.g, col.b, 0.95 if is_locked else 0.80)

	# 4 crisp corner brackets
	var tl := pos + Vector2(-half, -half)
	var tr := pos + Vector2(half, -half)
	var bl := pos + Vector2(-half, half)
	var br := pos + Vector2(half, half)

	c.draw_line(tl, tl + Vector2(corner, 0.0), bcol, line_w)
	c.draw_line(tl, tl + Vector2(0.0, corner), bcol, line_w)
	c.draw_line(tr, tr + Vector2(-corner, 0.0), bcol, line_w)
	c.draw_line(tr, tr + Vector2(0.0, corner), bcol, line_w)
	c.draw_line(bl, bl + Vector2(corner, 0.0), bcol, line_w)
	c.draw_line(bl, bl + Vector2(0.0, -corner), bcol, line_w)
	c.draw_line(br, br + Vector2(-corner, 0.0), bcol, line_w)
	c.draw_line(br, br + Vector2(0.0, -corner), bcol, line_w)

	# Rotating Imperial diamond reticle & LOCK badge for locked target
	if is_locked:
		var rot: float = _time * 1.15
		var diamond_r: float = half + 9.0 + sin(_time * 6.0) * 1.8
		var lock_col := Color(0.28, 1.0, 0.56, 0.88)
		var pts := PackedVector2Array()
		for k: int in range(4):
			var ang: float = rot + float(k) * (PI * 0.5)
			pts.append(pos + Vector2(cos(ang), sin(ang)) * diamond_r)
		for k: int in range(4):
			var p0: Vector2 = pts[k]
			var p1: Vector2 = pts[(k + 1) % 4]
			var seg_a: Vector2 = p0.lerp(p1, 0.24)
			var seg_b: Vector2 = p0.lerp(p1, 0.76)
			c.draw_line(p0, seg_a, lock_col, 1.5)
			c.draw_line(seg_b, p1, lock_col, 1.5)

		_draw_text_shadow(c, font, pos + Vector2(half + 10.0, 4.0), "LOCK", 10, lock_col)

	# Top label: Full Target Name + Distance when locked or close; compact distance when distant
	var label_text: String = "%s  %dm" % [t_name, int(roundf(dist))] if (is_locked or dist < 210.0) else "%dm" % int(roundf(dist))
	var label_size: Vector2 = font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	_draw_text_shadow(
		c,
		font,
		Vector2(pos.x - label_size.x * 0.5, pos.y - half - 6.0),
		label_text,
		11,
		Color(col.r, col.g, col.b, 0.96 if is_locked else 0.82)
	)

	# Mini shield (cyan) and hull (red/orange) bars below bracket
	var shield_ratio: float = _extract_ratio(t, "shield_ratio", "shields", "max_shields", -1.0)
	if shield_ratio < 0.0:
		shield_ratio = _extract_ratio(t, "shield_ratio", "shield", "max_shield", -1.0)
	var hull_ratio: float = _extract_ratio(t, "hull_ratio", "hull", "max_hull", -1.0)
	if hull_ratio < 0.0:
		hull_ratio = _extract_ratio(t, "hp_ratio", "hp", "max_hp", 1.0)

	var bar_w: float = maxf(38.0, half * 2.0)
	var bar_x: float = pos.x - bar_w * 0.5
	var bar_y: float = pos.y + half + 5.0

	if shield_ratio >= 0.0:
		var has_shield_bar: bool = shield_ratio > 0.001 or float(t.get("max_shields", t.get("max_shield", 0.0))) > 0.0
		if has_shield_bar:
			c.draw_rect(Rect2(bar_x, bar_y, bar_w, 3.0), Color(0.02, 0.06, 0.10, 0.75), true)
			c.draw_rect(Rect2(bar_x, bar_y, bar_w * clampf(shield_ratio, 0.0, 1.0), 3.0), COL_SHIELD_CYAN, true)
			bar_y += 4.5

	c.draw_rect(Rect2(bar_x, bar_y, bar_w, 3.5), Color(0.06, 0.02, 0.02, 0.78), true)
	var hull_col: Color = COL_ALERT_ORANGE if hull_ratio > 0.35 else COL_KILL_CRIMSON
	c.draw_rect(Rect2(bar_x, bar_y, bar_w * clampf(hull_ratio, 0.0, 1.0), 3.5), hull_col, true)


func _draw_offscreen_chevron(
	c: Control,
	font: Font,
	center: Vector2,
	rx: float,
	ry: float,
	screen_pos: Vector2,
	in_front: bool,
	dist: float,
	col: Color,
	is_locked: bool
) -> void:
	var dir: Vector2 = screen_pos - center
	if not in_front:
		dir = -dir
	if dir.length_squared() < 0.001:
		dir = Vector2(0.0, -1.0)
	else:
		dir = dir.normalized()

	var arrow_pos := Vector2(center.x + dir.x * rx, center.y + dir.y * ry)
	var perp := Vector2(-dir.y, dir.x)
	var size: float = 11.0 if is_locked else 8.0

	var tip: Vector2 = arrow_pos + dir * size
	var left: Vector2 = arrow_pos - dir * (size * 0.65) + perp * (size * 0.72)
	var right: Vector2 = arrow_pos - dir * (size * 0.65) - perp * (size * 0.72)
	var notch: Vector2 = arrow_pos - dir * (size * 0.25)

	var alpha: float = (0.95 if is_locked else 0.72)
	var fill_col := Color(col.r, col.g, col.b, alpha * 0.42)
	var stroke_col := Color(col.r, col.g, col.b, alpha)

	var poly := PackedVector2Array([tip, left, notch, right])
	c.draw_colored_polygon(poly, fill_col)
	c.draw_line(tip, left, stroke_col, 1.6)
	c.draw_line(tip, right, stroke_col, 1.6)
	c.draw_line(left, notch, stroke_col, 1.2)
	c.draw_line(right, notch, stroke_col, 1.2)

	if is_locked or dist < 900.0:
		var dist_text: String = "%dm" % int(roundf(dist))
		var tsize: Vector2 = font.get_string_size(dist_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
		var label_pos: Vector2 = arrow_pos - dir * 18.0 - Vector2(tsize.x * 0.5, -3.0)
		_draw_text_shadow(c, font, label_pos, dist_text, 10, stroke_col)


func _draw_hit_marker(c: Control, vp: Vector2) -> void:
	var center: Vector2 = vp * 0.5
	var progress: float = 1.0 - clampf(_hit_timer / maxf(_hit_duration, 0.001), 0.0, 1.0)
	var alpha: float = pow(1.0 - progress, 0.7)

	var col: Color
	if _hit_destroyed:
		col = COL_KILL_CRIMSON.lerp(COL_AMBUSH_GOLD, 0.35 * (1.0 - progress))
	elif _hit_shield:
		col = Color(0.42, 0.96, 1.0, 1.0)
	else:
		col = Color(0.55, 1.0, 0.62, 1.0)
	col.a = alpha

	var inner: float = (10.0 if _hit_destroyed else 7.5) + progress * (10.0 if _hit_destroyed else 4.5)
	var outer: float = (30.0 if _hit_destroyed else 19.0) + progress * (14.0 if _hit_destroyed else 6.0)
	var width: float = 2.8 if _hit_destroyed else 2.0

	var dirs: Array[Vector2] = [
		Vector2(1.0, 1.0).normalized(),
		Vector2(-1.0, 1.0).normalized(),
		Vector2(1.0, -1.0).normalized(),
		Vector2(-1.0, -1.0).normalized(),
	]
	for d: Vector2 in dirs:
		c.draw_line(center + d * inner, center + d * outer, col, width)

	if _hit_destroyed:
		var ring_r: float = 16.0 + progress * 34.0
		_draw_diamond(c, center, ring_r, Color(COL_AMBUSH_GOLD.r, COL_AMBUSH_GOLD.g, COL_AMBUSH_GOLD.b, alpha * 0.85), false, 1.8)


func _draw_banner(c: Control, vp: Vector2, font: Font) -> void:
	var elapsed: float = _banner_duration - _banner_timer
	var fade_in: float = clampf(elapsed / 0.16, 0.0, 1.0)
	var fade_out: float = clampf(_banner_timer / 0.65, 0.0, 1.0)
	var alpha: float = fade_in * fade_out
	var slide_y: float = (1.0 - fade_in) * -14.0

	var title_size: Vector2 = font.get_string_size(_banner_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	var sub_size: Vector2 = font.get_string_size(_banner_subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 12) if not _banner_subtitle.is_empty() else Vector2.ZERO

	var panel_w: float = maxf(maxf(title_size.x, sub_size.x) + 56.0, 280.0)
	var panel_h: float = 54.0 if not _banner_subtitle.is_empty() else 36.0
	var x: float = (vp.x - panel_w) * 0.5
	var y: float = vp.y * 0.13 + slide_y
	var rect := Rect2(x, y, panel_w, panel_h)

	c.draw_rect(rect, Color(0.015, 0.035, 0.06, 0.72 * alpha), true)
	var accent := Color(_banner_color.r, _banner_color.g, _banner_color.b, 0.92 * alpha)
	c.draw_rect(rect, Color(accent.r, accent.g, accent.b, 0.42 * alpha), false, 1.2)

	# Bold left & right accent bars
	c.draw_rect(Rect2(x, y, 4.0, panel_h), accent, true)
	c.draw_rect(Rect2(x + panel_w - 4.0, y, 4.0, panel_h), accent, true)

	var title_y: float = y + (25.0 if not _banner_subtitle.is_empty() else 24.0)
	_draw_text_shadow(
		c,
		font,
		Vector2(x + (panel_w - title_size.x) * 0.5, title_y),
		_banner_title,
		20,
		Color(accent.r, accent.g, accent.b, alpha)
	)

	if not _banner_subtitle.is_empty():
		_draw_text_shadow(
			c,
			font,
			Vector2(x + (panel_w - sub_size.x) * 0.5, y + 43.0),
			_banner_subtitle,
			12,
			Color(0.86, 0.94, 1.0, 0.90 * alpha)
		)


func _draw_top_left_telemetry(c: Control, font: Font) -> void:
	var wave: int = int(_snapshot.get("wave", 1))
	var active_targets: int = int(_snapshot.get("active_targets", 0))
	var total_targets: int = int(_snapshot.get("total_wave_targets", 0))
	var score: int = int(_snapshot.get("score", 0))
	var kills: int = int(_snapshot.get("kills", 0))
	var ambush_kills: int = int(_snapshot.get("ambush_kills", 0))

	var rect := Rect2(20.0, 20.0, 248.0, 78.0)
	_draw_imperial_panel(c, rect, COL_PANEL_BORDER)

	var x: float = rect.position.x + 12.0
	var y: float = rect.position.y + 20.0

	_draw_text_shadow(c, font, Vector2(x, y), "WAVE %02d" % wave, 14, COL_CLOAK_CYAN)
	var tgt_text: String = "TARGETS  %d / %d" % [active_targets, total_targets]
	var tgt_w: float = font.get_string_size(tgt_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	_draw_text_shadow(c, font, Vector2(rect.end.x - 12.0 - tgt_w, y), tgt_text, 12, COL_ALERT_ORANGE if active_targets > 0 else COL_LASER_GREEN)

	c.draw_line(Vector2(x, y + 8.0), Vector2(rect.end.x - 12.0, y + 8.0), Color(0.28, 0.62, 0.85, 0.25), 1.0)

	_draw_text_shadow(c, font, Vector2(x, y + 27.0), "SCORE", 11, COL_IMPERIAL_DIM)
	_draw_text_shadow(c, font, Vector2(x + 54.0, y + 28.0), "%06d" % score, 14, COL_IMPERIAL_WHITE)

	_draw_text_shadow(c, font, Vector2(x, y + 47.0), "KILLS  %d" % kills, 11, COL_IMPERIAL_WHITE)
	var amb_text: String = "AMBUSH  %d" % ambush_kills
	var amb_w: float = font.get_string_size(amb_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	_draw_text_shadow(c, font, Vector2(rect.end.x - 12.0 - amb_w, y + 47.0), amb_text, 11, COL_AMBUSH_GOLD)


func _draw_top_right_controls(c: Control, vp: Vector2, font: Font) -> void:
	var show_help: bool = bool(_snapshot.get("show_help", false))
	var panel_w: float = 304.0 if show_help else 148.0
	var rows: Array[Array] = [
		["MOUSE", "Squadrons Pitch / Yaw"],
		["W / S", "Speed Up / Slow Down"],
		["X", "50% Turn Sweet Spot"],
		["A / D", "Roll Left / Right"],
		["SHIFT", "Ion Afterburner"],
		["LMB / SPACE", "Fire Green Lasers"],
		["F", "Cycle Fire Mode"],
		["B / RMB", "Stygium Cloak"],
		["G", "Landing Gear / Liftoff"],
		["SPACE / SHIFT", "Repulsor Up / Down (Gear)"],
		["E", "Exit / Board Elevator Hatch"],
		["C / F5", "1st / 3rd Person"],
		["V", "Cycle Orbit Cam"],
		["ESC", "Free / Capture Mouse"],
		["H / M", "Controls / Mute"],
	]
	var panel_h: float = (34.0 + float(rows.size()) * 17.0) if show_help else 28.0
	var rect := Rect2(vp.x - panel_w - 20.0, 20.0, panel_w, panel_h)
	_draw_imperial_panel(c, rect, COL_PANEL_BORDER)

	var header: String = "[H] CONTROLS  %s" % ("[-]" if show_help else "[+]")
	_draw_text_shadow(c, font, Vector2(rect.position.x + 12.0, rect.position.y + 18.0), header, 12, COL_CLOAK_CYAN)

	if not show_help:
		return

	c.draw_line(
		Vector2(rect.position.x + 10.0, rect.position.y + 25.0),
		Vector2(rect.end.x - 10.0, rect.position.y + 25.0),
		Color(0.28, 0.62, 0.85, 0.25),
		1.0
	)

	var y: float = rect.position.y + 41.0
	for row: Array in rows:
		_draw_text_shadow(c, font, Vector2(rect.position.x + 12.0, y), str(row[0]), 11, COL_AMBUSH_GOLD)
		_draw_text_shadow(c, font, Vector2(rect.position.x + 118.0, y), str(row[1]), 11, COL_IMPERIAL_WHITE)
		y += 17.0


func _draw_bottom_left_flight(
	c: Control,
	vp: Vector2,
	font: Font,
	gear_deployed: bool,
	is_landed: bool,
	altitude_above_deck: float
) -> void:
	var speed: float = float(_snapshot.get("speed", 0.0))
	var throttle: float = clampf(float(_snapshot.get("throttle", 0.0)), 0.0, 1.0)
	var is_boosting: bool = bool(_snapshot.get("is_boosting", false))
	var raw_boost: float = float(_snapshot.get("boost_energy", 100.0))
	var boost_energy: float = clampf(raw_boost / 100.0 if raw_boost > 1.0 else raw_boost, 0.0, 1.0)
	var raw_weapon: float = float(_snapshot.get("weapon_energy", 100.0))
	var weapon_energy: float = clampf(raw_weapon / 100.0 if raw_weapon > 1.0 else raw_weapon, 0.0, 1.0)
	var fire_mode: int = int(_snapshot.get("fire_mode", GameConfig.FireMode.ALTERNATING))

	var fire_name: String = "ALTERNATING"
	if fire_mode >= 0 and fire_mode < GameConfig.FIRE_MODE_NAMES.size():
		fire_name = GameConfig.FIRE_MODE_NAMES[fire_mode]

	var panel_w: float = 296.0
	var panel_h: float = 166.0 if gear_deployed else 138.0
	var rect := Rect2(20.0, vp.y - panel_h - 20.0, panel_w, panel_h)
	var border_col: Color = COL_PANEL_BORDER
	if is_boosting:
		border_col = COL_CLOAK_CYAN
	elif gear_deployed:
		border_col = COL_MASKED_AMBER
	_draw_imperial_panel(c, rect, border_col)

	var x: float = rect.position.x + 14.0
	var y: float = rect.position.y + 26.0

	# Speed readout
	var spd_col: Color = COL_CLOAK_CYAN if is_boosting else COL_IMPERIAL_WHITE
	_draw_text_shadow(c, font, Vector2(x, y), "%03d" % int(roundf(speed)), 24, spd_col)
	_draw_text_shadow(c, font, Vector2(x + 56.0, y - 2.0), "M/S", 12, COL_IMPERIAL_DIM)

	if is_boosting:
		var pulse: float = 0.72 + 0.28 * sin(_time * 12.0)
		var boost_pill := Rect2(rect.end.x - 84.0, rect.position.y + 10.0, 70.0, 20.0)
		c.draw_rect(boost_pill, Color(0.10, 0.45, 0.62, 0.75 * pulse), true)
		c.draw_rect(boost_pill, Color(0.32, 0.96, 1.0, pulse), false, 1.2)
		_draw_text_shadow(c, font, Vector2(boost_pill.position.x + 12.0, boost_pill.position.y + 14.0), "BOOST", 11, Color(0.9, 1.0, 1.0, 1.0))

	# Telemetry bars
	var bar_x: float = x + 78.0
	var bar_w: float = rect.end.x - 14.0 - bar_x

	_draw_meter_row(c, font, x, y + 20.0, bar_x, bar_w, "THROTTLE", throttle, Color(0.95, 0.68, 0.24, 0.95))
	# 50% Squadrons peak agility sweet-spot marker on throttle bar
	var sweet_x: float = bar_x + bar_w * 0.5
	c.draw_line(Vector2(sweet_x, y + 9.0), Vector2(sweet_x, y + 22.0), Color(1.0, 1.0, 1.0, 0.78), 1.5)
	_draw_meter_row(c, font, x, y + 40.0, bar_x, bar_w, "ION BOOST", boost_energy, COL_CLOAK_CYAN)
	_draw_meter_row(c, font, x, y + 60.0, bar_x, bar_w, "LASER CAP", weapon_energy, COL_LASER_GREEN)

	# Gear Down / Landing Mode badge & ALT readout (3rd person / orbit)
	if gear_deployed:
		var gear_rect := Rect2(x, rect.end.y - 56.0, panel_w - 28.0, 20.0)
		var gear_accent: Color = COL_CLOAK_CYAN if is_landed else COL_MASKED_AMBER
		var gear_bg := Color(0.03, 0.12, 0.16, 0.82) if is_landed else Color(0.16, 0.11, 0.02, 0.82)
		c.draw_rect(gear_rect, gear_bg, true)
		c.draw_rect(gear_rect, Color(gear_accent.r, gear_accent.g, gear_accent.b, 0.70), false, 1.0)
		var gear_label: String = "GEAR DOWN / LANDED" if is_landed else "GEAR DOWN / LANDING MODE"
		_draw_text_shadow(c, font, Vector2(gear_rect.position.x + 8.0, gear_rect.position.y + 14.0), gear_label, 10, gear_accent)

		var alt_val: float = maxf(0.0, altitude_above_deck)
		var alt_text: String = "ALT %.1fm" % alt_val
		var alt_w: float = font.get_string_size(alt_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		_draw_text_shadow(c, font, Vector2(gear_rect.end.x - 8.0 - alt_w, gear_rect.position.y + 14.0), alt_text, 10, COL_IMPERIAL_WHITE)

	# Fire mode badge
	var badge_rect := Rect2(x, rect.end.y - 30.0, panel_w - 28.0, 20.0)
	c.draw_rect(badge_rect, Color(0.05, 0.16, 0.10, 0.78), true)
	c.draw_rect(badge_rect, Color(COL_LASER_GREEN.r, COL_LASER_GREEN.g, COL_LASER_GREEN.b, 0.55), false, 1.0)
	_draw_text_shadow(
		c,
		font,
		Vector2(badge_rect.position.x + 8.0, badge_rect.position.y + 14.0),
		"[F] %s" % fire_name,
		11,
		COL_LASER_GREEN
	)


func _draw_bottom_right_stealth(c: Control, vp: Vector2, font: Font) -> void:
	var cloak_active: bool = bool(_snapshot.get("cloak_active", false))
	var cloak_amount: float = clampf(float(_snapshot.get("cloak_amount", 0.0)), 0.0, 1.0)
	var raw_cloak: float = float(_snapshot.get("cloak_energy", 100.0))
	var cloak_energy: float = clampf(raw_cloak / 100.0 if raw_cloak > 1.0 else raw_cloak, 0.0, 1.0)
	var ambush_window: float = maxf(0.0, float(_snapshot.get("ambush_window", 0.0)))
	var camera_mode: int = int(_snapshot.get("camera_mode", GameConfig.CameraMode.COCKPIT))
	var muted: bool = bool(_snapshot.get("muted", false))

	var cam_name: String = "COCKPIT"
	if camera_mode >= 0 and camera_mode < GameConfig.CAMERA_MODE_NAMES.size():
		cam_name = GameConfig.CAMERA_MODE_NAMES[camera_mode]

	var panel_w: float = 286.0
	var panel_h: float = 114.0
	var rect := Rect2(vp.x - panel_w - 20.0, vp.y - panel_h - 20.0, panel_w, panel_h)
	var border_col: Color = COL_CLOAK_CYAN if cloak_active or cloak_amount > 0.15 else COL_PANEL_BORDER
	_draw_imperial_panel(c, rect, border_col)

	var x: float = rect.position.x + 14.0
	var y: float = rect.position.y + 22.0

	_draw_text_shadow(c, font, Vector2(x, y), "[B / RMB] STYGIUM CLOAK", 12, COL_CLOAK_CYAN if cloak_active else COL_IMPERIAL_WHITE)

	var status_str: String = "READY"
	var status_col: Color = COL_LASER_GREEN
	if cloak_active:
		status_str = "CLOAKED"
		status_col = COL_CLOAK_CYAN
	elif ambush_window > 0.05:
		status_str = "AMBUSH"
		status_col = COL_AMBUSH_GOLD
	elif cloak_energy < 0.25:
		status_str = "CHARGING"
		status_col = COL_ALERT_ORANGE

	var st_w: float = font.get_string_size(status_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	_draw_text_shadow(c, font, Vector2(rect.end.x - 14.0 - st_w, y), status_str, 11, status_col)

	# Prominent Stygium Cloak Energy Bar
	var bar_rect := Rect2(x, y + 10.0, panel_w - 28.0, 14.0)
	c.draw_rect(bar_rect, Color(0.01, 0.05, 0.09, 0.88), true)
	var fill_w: float = bar_rect.size.x * cloak_energy
	var bar_col: Color = COL_CLOAK_CYAN if cloak_energy > 0.22 else COL_ALERT_ORANGE
	if fill_w > 0.5:
		c.draw_rect(Rect2(bar_rect.position, Vector2(fill_w, bar_rect.size.y)), bar_col, true)
		if cloak_active:
			var sheen_x: float = bar_rect.position.x + fmod(_time * 160.0, maxf(fill_w, 1.0))
			var sheen_w: float = minf(26.0, bar_rect.position.x + fill_w - sheen_x)
			if sheen_w > 1.0:
				c.draw_rect(Rect2(sheen_x, bar_rect.position.y, sheen_w, bar_rect.size.y), Color(0.85, 1.0, 1.0, 0.45), true)
	c.draw_rect(bar_rect, Color(0.32, 0.85, 1.0, 0.50), false, 1.0)

	# Percentage inside/beside bar
	var pct_str: String = "%d%%" % int(roundf(cloak_energy * 100.0))
	_draw_text_shadow(c, font, Vector2(x, y + 40.0), "CRYSTAL CHARGE: %s" % pct_str, 11, COL_IMPERIAL_DIM)

	# Bottom Camera & Audio status badges
	var pill_y: float = rect.end.y - 30.0
	var cam_rect := Rect2(x, pill_y, 148.0, 20.0)
	c.draw_rect(cam_rect, Color(0.04, 0.09, 0.14, 0.80), true)
	c.draw_rect(cam_rect, Color(0.30, 0.68, 0.90, 0.52), false, 1.0)
	_draw_text_shadow(c, font, Vector2(cam_rect.position.x + 8.0, cam_rect.position.y + 14.0), "[C] %s" % cam_name, 11, COL_IMPERIAL_WHITE)

	var mute_rect := Rect2(cam_rect.end.x + 8.0, pill_y, rect.end.x - 14.0 - (cam_rect.end.x + 8.0), 20.0)
	var mute_bg := Color(0.20, 0.05, 0.05, 0.82) if muted else Color(0.04, 0.09, 0.14, 0.80)
	var mute_border := Color(1.0, 0.36, 0.30, 0.72) if muted else Color(0.30, 0.68, 0.90, 0.52)
	var mute_text := "[M] MUTED" if muted else "[M] AUDIO"
	c.draw_rect(mute_rect, mute_bg, true)
	c.draw_rect(mute_rect, mute_border, false, 1.0)
	_draw_text_shadow(
		c,
		font,
		Vector2(mute_rect.position.x + 8.0, mute_rect.position.y + 14.0),
		mute_text,
		11,
		COL_ALERT_ORANGE if muted else COL_IMPERIAL_WHITE
	)


func _draw_meter_row(
	c: Control,
	font: Font,
	label_x: float,
	baseline_y: float,
	bar_x: float,
	bar_w: float,
	label: String,
	ratio: float,
	fill_col: Color
) -> void:
	_draw_text_shadow(c, font, Vector2(label_x, baseline_y), label, 11, COL_IMPERIAL_DIM)
	var bar_rect := Rect2(bar_x, baseline_y - 9.0, bar_w, 9.0)
	c.draw_rect(bar_rect, Color(0.015, 0.04, 0.07, 0.86), true)
	c.draw_rect(Rect2(bar_rect.position, Vector2(bar_w * clampf(ratio, 0.0, 1.0), bar_rect.size.y)), fill_col, true)
	c.draw_rect(bar_rect, Color(fill_col.r, fill_col.g, fill_col.b, 0.35), false, 1.0)


func _draw_imperial_panel(c: Control, rect: Rect2, border_col: Color) -> void:
	c.draw_rect(rect, COL_PANEL_BG, true)
	c.draw_rect(rect, Color(border_col.r, border_col.g, border_col.b, 0.42), false, 1.0)

	# Crisp corner accent ticks
	var tick: float = 8.0
	var bright := Color(border_col.r, border_col.g, border_col.b, 0.90)
	var p: Vector2 = rect.position
	var e: Vector2 = rect.end
	c.draw_line(p, p + Vector2(tick, 0.0), bright, 1.8)
	c.draw_line(p, p + Vector2(0.0, tick), bright, 1.8)
	c.draw_line(Vector2(e.x, p.y), Vector2(e.x - tick, p.y), bright, 1.8)
	c.draw_line(Vector2(e.x, p.y), Vector2(e.x, p.y + tick), bright, 1.8)
	c.draw_line(Vector2(p.x, e.y), Vector2(p.x + tick, e.y), bright, 1.8)
	c.draw_line(Vector2(p.x, e.y), Vector2(p.x, e.y - tick), bright, 1.8)
	c.draw_line(e, e + Vector2(-tick, 0.0), bright, 1.8)
	c.draw_line(e, e + Vector2(0.0, -tick), bright, 1.8)


func _draw_diamond(c: Control, center: Vector2, radius: float, color: Color, filled: bool, width: float = 1.5) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius, 0.0),
	])
	if filled:
		c.draw_colored_polygon(pts, color)
	else:
		for i: int in range(4):
			c.draw_line(pts[i], pts[(i + 1) % 4], color, width)


func _draw_dashed(
	c: Control,
	from: Vector2,
	to: Vector2,
	color: Color,
	width: float,
	dash_len: float,
	gap_len: float
) -> void:
	var total: float = from.distance_to(to)
	if total <= 0.5:
		return
	var dir: Vector2 = (to - from) / total
	var step: float = dash_len + gap_len
	var dist: float = 0.0
	while dist < total:
		var seg_end: float = minf(dist + dash_len, total)
		c.draw_line(from + dir * dist, from + dir * seg_end, color, width)
		dist += step


func _draw_text_shadow(c: Control, font: Font, pos: Vector2, text: String, font_size: int, color: Color) -> void:
	var shadow_col := Color(0.0, 0.0, 0.0, color.a * 0.72)
	c.draw_string(font, pos + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, shadow_col)
	c.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _extract_ratio(d: Dictionary, ratio_key: String, cur_key: String, max_key: String, fallback: float) -> float:
	if d.has(ratio_key):
		return clampf(float(d.get(ratio_key, fallback)), 0.0, 1.0)
	if d.has(cur_key) and d.has(max_key):
		var max_val: float = float(d.get(max_key, 0.0))
		if max_val > 0.0001:
			return clampf(float(d.get(cur_key, 0.0)) / max_val, 0.0, 1.0)
		return 0.0
	return fallback
