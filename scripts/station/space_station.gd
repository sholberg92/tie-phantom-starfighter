class_name SpaceStation
extends Node3D

const HANGAR_SHIELD_SHADER_PATH: String = "res://shaders/hangar_shield.gdshader"

const SHIELD_LOCAL_Z: float = 47.2
const APPROACH_TRIGGER_DIST: float = 260.0
const PAD_ALIGN_RADIUS: float = 13.0
const SHIELD_RIPPLE_RANGE: float = 18.0

const CATWALK_HEIGHT: float = 3.6
const RAMP_ANGLE_DEG: float = 22.0

# Derived hangar bay geometry constants (populated from GameConfig in _ready)
var _hangar_half_w: float = 24.0
var _hangar_half_l: float = 48.0
var _hangar_deck_y: float = -11.0
var _hangar_ceil_y: float = 15.0
var _hangar_mid_y: float = 2.0
var _catwalk_top_y: float = -7.4

# Shared unit primitive meshes
var _unit_box: BoxMesh
var _unit_cyl: CylinderMesh
var _unit_sphere: SphereMesh

# Shared palette materials
var _mat_hull_dark: StandardMaterial3D
var _mat_hull_mid: StandardMaterial3D
var _mat_hull_light: StandardMaterial3D
var _mat_hull_trim: StandardMaterial3D
var _mat_deck_gloss: StandardMaterial3D
var _mat_deck_seam: StandardMaterial3D
var _mat_catwalk_grate: StandardMaterial3D
var _mat_hazard_yellow: StandardMaterial3D
var _mat_hazard_black: StandardMaterial3D
var _mat_crate_olive: StandardMaterial3D
var _mat_crate_steel: StandardMaterial3D
var _mat_window_warm: StandardMaterial3D
var _mat_wall_light: StandardMaterial3D
var _mat_ceil_light: StandardMaterial3D
var _mat_cyan_glow: StandardMaterial3D
var _mat_amber_glow: StandardMaterial3D
var _mat_red_glow: StandardMaterial3D
var _mat_green_glow: StandardMaterial3D

# Dynamic animated components
var _shield_mat: ShaderMaterial
var _pad_beacon_mat: StandardMaterial3D
var _pad_ring_mat: StandardMaterial3D
var _approach_strobe_mats: Array[StandardMaterial3D] = []
var _runway_strip_mats: Array[StandardMaterial3D] = []
var _nav_beacon_red_mat: StandardMaterial3D
var _nav_beacon_white_mat: StandardMaterial3D
var _reactor_glow_mat: StandardMaterial3D
var _droid_eye_mat: StandardMaterial3D
var _comms_dish_pivot: Node3D
var _pad_marker: Node3D

# Runtime state
var _elapsed: float = 0.0
var _has_prev_ship_pos: bool = false
var _prev_ship_local: Vector3 = Vector3.ZERO
var _shield_ripple_boost: float = 0.0
var _pad_green_blend: float = 0.0


func _ready() -> void:
	position = GameConfig.STATION_POS
	rotation_degrees = GameConfig.STATION_ROT_DEG

	_hangar_half_w = GameConfig.HANGAR_SIZE.x * 0.5
	_hangar_half_l = GameConfig.HANGAR_SIZE.z * 0.5
	_hangar_deck_y = GameConfig.HANGAR_DECK_LOCAL_Y
	_hangar_ceil_y = _hangar_deck_y + GameConfig.HANGAR_SIZE.y
	_hangar_mid_y = (_hangar_deck_y + _hangar_ceil_y) * 0.5
	_catwalk_top_y = _hangar_deck_y + CATWALK_HEIGHT

	_init_primitives_and_materials()

	_pad_marker = Node3D.new()
	_pad_marker.name = "Pad01Marker"
	_pad_marker.position = GameConfig.LANDING_PAD_LOCAL
	add_child(_pad_marker)

	_build_exterior_superstructure()
	_build_dorsal_command_tower()
	_build_ventral_reactor_assembly()
	_build_approach_guide_rails()
	_build_hangar_bay_shell_and_deck()
	_build_landing_pad_01()
	_build_hangar_walls_ceiling_and_crane()
	_build_rear_blast_doors()
	_build_observation_catwalk_and_ramp()
	_build_hangar_props()
	_build_magcon_shield_and_emitters()
	_build_interior_lighting()


func _init_primitives_and_materials() -> void:
	_unit_box = BoxMesh.new()
	_unit_box.size = Vector3.ONE

	_unit_cyl = CylinderMesh.new()
	_unit_cyl.top_radius = 0.5
	_unit_cyl.bottom_radius = 0.5
	_unit_cyl.height = 1.0
	_unit_cyl.radial_segments = 16

	_unit_sphere = SphereMesh.new()
	_unit_sphere.radius = 0.5
	_unit_sphere.height = 1.0
	_unit_sphere.radial_segments = 14
	_unit_sphere.rings = 10

	# Imperial brutalist steel & gunmetal palette
	_mat_hull_dark = _make_std_mat(Color(0.11, 0.125, 0.145), 0.36, 0.62)
	_mat_hull_mid = _make_std_mat(Color(0.19, 0.21, 0.24), 0.32, 0.54)
	_mat_hull_light = _make_std_mat(Color(0.28, 0.305, 0.34), 0.28, 0.48)
	_mat_hull_trim = _make_std_mat(Color(0.07, 0.08, 0.095), 0.48, 0.45)

	# Glossy dark Imperial obsidian-slate hangar deck floor
	_mat_deck_gloss = _make_std_mat(Color(0.055, 0.065, 0.082), 0.46, 0.21)
	_mat_deck_seam = _make_std_mat(Color(0.032, 0.038, 0.048), 0.30, 0.58)
	_mat_catwalk_grate = _make_std_mat(Color(0.13, 0.145, 0.165), 0.45, 0.42)

	# Industrial accents & cargo crates
	_mat_hazard_yellow = _make_std_mat(Color(0.76, 0.56, 0.10), 0.15, 0.52)
	_mat_hazard_black = _make_std_mat(Color(0.05, 0.055, 0.06), 0.20, 0.62)
	_mat_crate_olive = _make_std_mat(Color(0.20, 0.22, 0.19), 0.22, 0.58)
	_mat_crate_steel = _make_std_mat(Color(0.24, 0.26, 0.29), 0.42, 0.44)

	# Tasteful low-bloom architectural emissives (cleanly tuned for glow_hdr_threshold = 1.85)
	_mat_window_warm = _make_std_mat(Color(0.95, 0.86, 0.66), 0.0, 0.4, Color(1.0, 0.84, 0.55), 1.35, true)
	_mat_wall_light = _make_std_mat(Color(0.84, 0.93, 1.0), 0.0, 0.3, Color(0.78, 0.91, 1.0), 1.48, true)
	_mat_ceil_light = _make_std_mat(Color(0.92, 0.96, 1.0), 0.0, 0.3, Color(0.88, 0.95, 1.0), 1.55, true)
	_mat_cyan_glow = _make_std_mat(Color(0.25, 0.85, 1.0), 0.0, 0.25, Color(0.20, 0.82, 1.0), 1.65, true)
	_mat_amber_glow = _make_std_mat(Color(1.0, 0.66, 0.18), 0.0, 0.3, Color(1.0, 0.62, 0.16), 1.55, true)
	_mat_red_glow = _make_std_mat(Color(1.0, 0.20, 0.14), 0.0, 0.3, Color(1.0, 0.18, 0.12), 1.65, true)
	_mat_green_glow = _make_std_mat(Color(0.20, 0.95, 0.46), 0.0, 0.3, Color(0.18, 0.95, 0.44), 1.55, true)

	_pad_beacon_mat = _make_std_mat(Color(1.0, 0.62, 0.14), 0.0, 0.25, Color(1.0, 0.62, 0.14), 1.70, true)
	_pad_ring_mat = _make_std_mat(Color(1.0, 0.64, 0.16), 0.0, 0.25, Color(1.0, 0.64, 0.16), 1.35, true)
	_nav_beacon_red_mat = _make_std_mat(Color(1.0, 0.18, 0.12), 0.0, 0.2, Color(1.0, 0.18, 0.12), 2.10, true)
	_nav_beacon_white_mat = _make_std_mat(Color(0.88, 0.95, 1.0), 0.0, 0.2, Color(0.85, 0.94, 1.0), 1.95, true)
	_reactor_glow_mat = _make_std_mat(Color(0.22, 0.78, 1.0), 0.0, 0.2, Color(0.18, 0.76, 1.0), 1.65, true)
	_droid_eye_mat = _make_std_mat(Color(1.0, 0.65, 0.15), 0.0, 0.2, Color(1.0, 0.62, 0.14), 1.55, true)


func _make_std_mat(
	albedo: Color,
	metallic: float,
	roughness: float,
	emission: Color = Color.BLACK,
	emission_energy: float = 0.0,
	unshaded: bool = false
) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


func _add_box(
	parent: Node3D,
	pos: Vector3,
	size: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO,
	with_collider: bool = false,
	cast_shadows: bool = true
) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _unit_box
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = size
	mi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadows
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	parent.add_child(mi)

	if with_collider:
		_add_collider_box(parent, pos, size, rot_deg)
	return mi


func _add_collider_box(
	parent: Node3D,
	pos: Vector3,
	size: Vector3,
	rot_deg: Vector3 = Vector3.ZERO
) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.position = pos
	body.rotation_degrees = rot_deg
	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)
	return body


func _add_cyl(
	parent: Node3D,
	pos: Vector3,
	radius: float,
	height: float,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO,
	with_collider: bool = false,
	cast_shadows: bool = true
) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _unit_cyl
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = Vector3(radius * 2.0, height, radius * 2.0)
	mi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadows
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	parent.add_child(mi)

	if with_collider:
		var body: StaticBody3D = StaticBody3D.new()
		body.position = pos
		body.rotation_degrees = rot_deg
		var col: CollisionShape3D = CollisionShape3D.new()
		var shape: CylinderShape3D = CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		col.shape = shape
		body.add_child(col)
		parent.add_child(body)
	return mi


func _add_sphere(
	parent: Node3D,
	pos: Vector3,
	radius: float,
	mat: Material,
	cast_shadows: bool = false
) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _unit_sphere
	mi.material_override = mat
	mi.position = pos
	mi.scale = Vector3.ONE * (radius * 2.0)
	mi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadows
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	parent.add_child(mi)
	return mi


# ==============================================================================
# 1. EXTERIOR IMPERIAL BRUTALIST STATION ARCHITECTURE (~94m W x 58m H x 120m L)
# ==============================================================================

func _build_exterior_superstructure() -> void:
	var ext: Node3D = Node3D.new()
	ext.name = "ExteriorSuperstructure"
	add_child(ext)

	# Massive Port & Starboard armored flank blocks surrounding the hollow hangar (x = +-24..+-44)
	for side: float in [-1.0, 1.0]:
		# Primary inner-to-mid flank block (x: 24..43, y: -20..+24, z: -60..+50)
		_add_box(ext, Vector3(side * 33.5, 2.0, -5.0), Vector3(19.0, 44.0, 110.0), _mat_hull_dark, Vector3.ZERO, true)
		# Outer stepped armored wing cheek (extends total width to ~94m: x = +-47)
		_add_box(ext, Vector3(side * 44.5, 2.0, -10.0), Vector3(5.2, 26.0, 92.0), _mat_hull_mid, Vector3.ZERO, true)
		# Upper & lower octagonal bevel armor wedges
		_add_box(ext, Vector3(side * 38.5, 22.0, -8.0), Vector3(15.0, 7.5, 98.0), _mat_hull_mid, Vector3(0.0, 0.0, -side * 26.0))
		_add_box(ext, Vector3(side * 38.5, -18.0, -8.0), Vector3(15.0, 7.5, 98.0), _mat_hull_mid, Vector3(0.0, 0.0, side * 26.0))

		# Forward armored mouth jaw piers framing the hangar opening (z: +48..+54)
		_add_box(ext, Vector3(side * 32.0, 2.0, 51.0), Vector3(15.5, 34.0, 6.0), _mat_hull_light, Vector3.ZERO, true)
		_add_box(ext, Vector3(side * 24.8, 2.0, 51.5), Vector3(1.6, 28.0, 5.2), _mat_hull_trim)

		# Layered exterior armor rib buttresses along flanks
		for rib_idx: int in range(7):
			var rz: float = -48.0 + float(rib_idx) * 15.5
			_add_box(ext, Vector3(side * 46.8, 2.0, rz), Vector3(2.4, 28.5, 3.6), _mat_hull_light)
			_add_box(ext, Vector3(side * 43.2, 16.5, rz), Vector3(4.5, 4.0, 3.2), _mat_hull_trim, Vector3(0.0, 0.0, -side * 26.0))

		# Recessed dark trench + glowing warm Imperial viewport strips along outer flanks
		_add_box(ext, Vector3(side * 47.15, 6.2, -10.0), Vector3(0.45, 2.4, 78.0), _mat_hull_trim, Vector3.ZERO, false, false)
		_add_box(ext, Vector3(side * 47.15, -2.2, -10.0), Vector3(0.45, 2.4, 78.0), _mat_hull_trim, Vector3.ZERO, false, false)
		for win_idx: int in range(10):
			var wz: float = -44.0 + float(win_idx) * 7.6
			_add_box(ext, Vector3(side * 47.35, 6.2, wz), Vector3(0.25, 0.72, 4.6), _mat_window_warm, Vector3.ZERO, false, false)
			if win_idx % 2 == 0:
				_add_box(ext, Vector3(side * 47.35, -2.2, wz), Vector3(0.25, 0.72, 4.2), _mat_window_warm, Vector3.ZERO, false, false)

		# Front-facing armored viewport strips on the mouth piers
		for fv: int in range(3):
			var fy: float = -7.0 + float(fv) * 9.0
			_add_box(ext, Vector3(side * 33.0, fy, 54.1), Vector3(8.5, 0.75, 0.25), _mat_window_warm, Vector3.ZERO, false, false)

	# Upper Dorsal Armored Deck & Overhanging Hangar Brow (y: +15..+27)
	_add_box(ext, Vector3(0.0, 21.0, -4.0), Vector3(82.0, 12.0, 114.0), _mat_hull_dark, Vector3.ZERO, true)
	_add_box(ext, Vector3(0.0, 27.5, -8.0), Vector3(64.0, 3.0, 96.0), _mat_hull_mid)
	# Overhanging brow armor lip above the hangar mouth (z: +48..+56)
	_add_box(ext, Vector3(0.0, 20.5, 53.5), Vector3(72.0, 10.5, 5.5), _mat_hull_light, Vector3.ZERO, true)
	_add_box(ext, Vector3(0.0, 15.6, 53.5), Vector3(52.0, 1.4, 5.8), _mat_hull_trim)

	# Illuminated Docking Bay Header Strip on the Front Brow (above hangar mouth)
	_add_box(ext, Vector3(0.0, 21.2, 56.35), Vector3(30.0, 2.8, 0.4), _mat_hull_trim, Vector3.ZERO, false, false)
	for b_idx: int in range(5):
		var bx: float = -12.0 + float(b_idx) * 6.0
		_add_box(ext, Vector3(bx, 21.2, 56.55), Vector3(3.6, 0.9, 0.22), _mat_cyan_glow, Vector3.ZERO, false, false)
	_add_box(ext, Vector3(-20.0, 21.2, 56.55), Vector3(2.2, 1.1, 0.22), _mat_amber_glow, Vector3.ZERO, false, false)
	_add_box(ext, Vector3(20.0, 21.2, 56.55), Vector3(2.2, 1.1, 0.22), _mat_amber_glow, Vector3.ZERO, false, false)

	# Dorsal spine armor ribs
	for d_idx: int in range(6):
		var dz: float = -46.0 + float(d_idx) * 18.0
		_add_box(ext, Vector3(0.0, 29.2, dz), Vector3(60.0, 1.8, 3.2), _mat_hull_light)

	# Lower Ventral Armored Keel (y: -24..-11)
	_add_box(ext, Vector3(0.0, -17.5, -5.0), Vector3(78.0, 13.0, 112.0), _mat_hull_dark, Vector3.ZERO, true)
	_add_box(ext, Vector3(0.0, -12.2, 51.5), Vector3(56.0, 2.4, 4.5), _mat_hull_light, Vector3.ZERO, true)

	# Rear Armored Stern Bulkhead (z: -66..-48)
	_add_box(ext, Vector3(0.0, 2.0, -57.0), Vector3(84.0, 44.0, 18.0), _mat_hull_dark, Vector3.ZERO, true)
	_add_box(ext, Vector3(0.0, 2.0, -66.5), Vector3(62.0, 30.0, 3.5), _mat_hull_mid)
	# Rear orbital station-keeping thruster pods
	for sx: float in [-22.0, 0.0, 22.0]:
		_add_cyl(ext, Vector3(sx, 2.0, -69.2), 5.6, 4.5, _mat_hull_trim, Vector3(90.0, 0.0, 0.0))
		_add_cyl(ext, Vector3(sx, 2.0, -70.6), 3.6, 1.2, _reactor_glow_mat, Vector3(90.0, 0.0, 0.0), false, false)

	# Corner Exterior Navigation Beacons (Red Port, White/Cyan Starboard & Dorsal Corners)
	var red_corners: Array[Vector3] = [
		Vector3(-46.2, 24.5, 53.5),
		Vector3(-46.2, -20.5, 53.5),
		Vector3(-45.0, 24.0, -62.0),
		Vector3(-45.0, -20.0, -62.0),
	]
	var white_corners: Array[Vector3] = [
		Vector3(46.2, 24.5, 53.5),
		Vector3(46.2, -20.5, 53.5),
		Vector3(45.0, 24.0, -62.0),
		Vector3(45.0, -20.0, -62.0),
	]
	for rc: Vector3 in red_corners:
		_add_sphere(ext, rc, 1.15, _nav_beacon_red_mat, false)
	for wc: Vector3 in white_corners:
		_add_sphere(ext, wc, 1.15, _nav_beacon_white_mat, false)


func _build_dorsal_command_tower() -> void:
	var tower: Node3D = Node3D.new()
	tower.name = "DorsalCommandTower"
	tower.position = Vector3(0.0, 29.0, -20.0)
	add_child(tower)

	# Imperial terraced tower base & armored bridge neck
	_add_box(tower, Vector3(0.0, 2.5, 0.0), Vector3(36.0, 5.0, 28.0), _mat_hull_mid)
	_add_box(tower, Vector3(0.0, 8.0, -1.5), Vector3(16.0, 9.0, 15.0), _mat_hull_dark)
	# Wide angular Imperial Command Bridge head
	_add_box(tower, Vector3(0.0, 14.5, 0.5), Vector3(34.0, 5.5, 13.0), _mat_hull_light)
	_add_box(tower, Vector3(0.0, 17.8, -0.5), Vector3(24.0, 2.2, 10.0), _mat_hull_mid)

	# Glowing forward command bridge viewport slit
	_add_box(tower, Vector3(0.0, 14.4, 7.05), Vector3(26.0, 1.35, 0.28), _mat_hull_trim, Vector3.ZERO, false, false)
	_add_box(tower, Vector3(0.0, 14.4, 7.22), Vector3(23.5, 0.72, 0.16), _mat_window_warm, Vector3.ZERO, false, false)

	# Twin Imperial sensor/deflector globe domes flanking the bridge roof
	for side: float in [-1.0, 1.0]:
		_add_cyl(tower, Vector3(side * 11.5, 18.8, 0.0), 1.4, 3.0, _mat_hull_trim)
		_add_sphere(tower, Vector3(side * 11.5, 21.4, 0.0), 3.1, _mat_hull_light, true)
		_add_sphere(tower, Vector3(side * 16.5, 17.2, 6.2), 0.75, _nav_beacon_red_mat if side < 0.0 else _nav_beacon_white_mat, false)

	# Central tall communications spire + slowly rotating radar/sensor dish array
	_add_cyl(tower, Vector3(0.0, 22.8, -1.0), 0.9, 8.2, _mat_hull_trim)

	_comms_dish_pivot = Node3D.new()
	_comms_dish_pivot.name = "RotatingCommsArray"
	_comms_dish_pivot.position = Vector3(0.0, 27.2, -1.0)
	tower.add_child(_comms_dish_pivot)

	_add_box(_comms_dish_pivot, Vector3(0.0, 0.0, 0.0), Vector3(13.5, 0.8, 1.1), _mat_hull_light)
	_add_box(_comms_dish_pivot, Vector3(0.0, 1.2, 0.0), Vector3(9.5, 2.2, 0.5), _mat_hull_mid)
	_add_box(_comms_dish_pivot, Vector3(0.0, 2.6, 0.0), Vector3(15.0, 0.4, 0.4), _mat_hull_trim)
	_add_sphere(_comms_dish_pivot, Vector3(-7.4, 0.0, 0.0), 0.55, _nav_beacon_red_mat, false)
	_add_sphere(_comms_dish_pivot, Vector3(7.4, 0.0, 0.0), 0.55, _nav_beacon_white_mat, false)
	_add_sphere(_comms_dish_pivot, Vector3(0.0, 3.2, 0.0), 0.65, _mat_cyan_glow, false)


func _build_ventral_reactor_assembly() -> void:
	var ventral: Node3D = Node3D.new()
	ventral.name = "VentralReactorCore"
	ventral.position = Vector3(0.0, -24.0, -14.0)
	add_child(ventral)

	# Armored ventral reactor collar & glowing cyan core cylinder
	_add_cyl(ventral, Vector3(0.0, -4.5, 0.0), 11.5, 9.0, _mat_hull_mid)
	_add_cyl(ventral, Vector3(0.0, -10.5, 0.0), 7.2, 8.5, _reactor_glow_mat, Vector3.ZERO, false, false)
	# Horizontal armored radiator containment rings around core
	for r_idx: int in range(3):
		var ry: float = -7.8 - float(r_idx) * 2.6
		_add_cyl(ventral, Vector3(0.0, ry, 0.0), 8.6, 0.9, _mat_hull_trim)
	_add_cyl(ventral, Vector3(0.0, -15.5, 0.0), 5.4, 2.6, _mat_hull_dark)

	# 4 sweeping ventral radiator/stabilizer fins
	for fin_idx: int in range(4):
		var angle_deg: float = 45.0 + float(fin_idx) * 90.0
		var fin_holder: Node3D = Node3D.new()
		fin_holder.rotation_degrees = Vector3(0.0, angle_deg, 0.0)
		ventral.add_child(fin_holder)
		_add_box(fin_holder, Vector3(13.0, -7.0, 0.0), Vector3(14.0, 11.5, 2.2), _mat_hull_dark, Vector3(0.0, 0.0, -18.0))
		_add_box(fin_holder, Vector3(19.5, -9.8, 0.0), Vector3(2.4, 7.0, 2.6), _mat_hull_light, Vector3(0.0, 0.0, -18.0))
		_add_sphere(fin_holder, Vector3(20.6, -12.8, 0.0), 0.75, _nav_beacon_red_mat, false)


func _build_approach_guide_rails() -> void:
	var rails: Node3D = Node3D.new()
	rails.name = "ExteriorApproachGuideRails"
	add_child(rails)

	# Twin long exterior truss booms flanking the approach funnel from z = +48 out to z = +115
	# Placed at x = +-26.5 so the entire 48m hangar corridor remains wide open!
	var rail_z_start: float = 48.0
	var rail_z_end: float = 115.0
	var rail_len: float = rail_z_end - rail_z_start
	var rail_z_mid: float = (rail_z_start + rail_z_end) * 0.5

	for side: float in [-1.0, 1.0]:
		var rx: float = side * 26.8
		# Lower & upper structural guide rails
		_add_box(rails, Vector3(rx, -9.4, rail_z_mid), Vector3(1.5, 1.5, rail_len), _mat_hull_mid, Vector3.ZERO, true)
		_add_box(rails, Vector3(rx, 13.0, rail_z_mid), Vector3(1.3, 1.3, rail_len), _mat_hull_mid, Vector3.ZERO, true)
		# Outer structural side chord
		_add_box(rails, Vector3(rx + side * 2.2, 1.8, rail_z_mid - 8.0), Vector3(1.1, 1.1, rail_len - 16.0), _mat_hull_dark)

		# Vertical cross-stanchions tying lower & upper guide booms cleanly
		for s_idx: int in range(6):
			var sz: float = 54.0 + float(s_idx) * 12.0
			_add_box(rails, Vector3(rx + side * 0.9, 1.8, sz), Vector3(1.0, 22.8, 1.2), _mat_hull_trim)

	# 8 Sequential Chasing Landing Strobe Rings (index 0 = farthest z=112 -> index 7 = mouth z=49)
	_approach_strobe_mats.clear()
	for idx: int in range(8):
		var z_pos: float = 112.0 - float(idx) * 9.0
		var is_mouth_pair: bool = idx >= 6
		var base_col: Color = Color(1.0, 0.65, 0.16) if is_mouth_pair else Color(0.18, 0.84, 1.0)
		var strobe_mat: StandardMaterial3D = _make_std_mat(base_col, 0.0, 0.2, base_col, 1.8, true)
		_approach_strobe_mats.append(strobe_mat)

		for side: float in [-1.0, 1.0]:
			# Lower inward-facing beacon bar
			_add_box(rails, Vector3(side * 25.8, -9.4, z_pos), Vector3(0.65, 1.0, 2.2), strobe_mat, Vector3.ZERO, false, false)
			# Upper inward-facing beacon bar
			_add_box(rails, Vector3(side * 25.8, 13.0, z_pos), Vector3(0.65, 0.9, 2.0), strobe_mat, Vector3.ZERO, false, false)
			# Forward tip accent beacon on outermost pylon
			if idx == 0:
				_add_sphere(rails, Vector3(side * 26.8, -9.4, 115.6), 0.95, strobe_mat, false)
				_add_sphere(rails, Vector3(side * 26.8, 13.0, 115.6), 0.95, strobe_mat, false)


# ==============================================================================
# 2. HANGAR BAY SHELL, GLOSSY DECK FLOOR & RUNWAY STRIPS (WITH COLLIDERS)
# ==============================================================================

func _build_hangar_bay_shell_and_deck() -> void:
	var bay: Node3D = Node3D.new()
	bay.name = "HangarBayDeckAndShell"
	add_child(bay)

	# Glossy Dark Imperial Hangar Deck Floor — EXACT top surface at y = _hangar_deck_y (-11.0)!
	var deck_thickness: float = 2.0
	_add_box(
		bay,
		Vector3(0.0, _hangar_deck_y - deck_thickness * 0.5, 0.0),
		Vector3(GameConfig.HANGAR_SIZE.x + 0.6, deck_thickness, GameConfig.HANGAR_SIZE.z + 0.6),
		_mat_deck_gloss,
		Vector3.ZERO,
		true,
		false
	)

	# Architectural floor plate seam grid (flush decorative dark strips, zero collider)
	var seam_y: float = _hangar_deck_y + 0.008
	for gx: int in range(-3, 4):
		var sx: float = float(gx) * 6.0
		_add_box(bay, Vector3(sx, seam_y, 0.0), Vector3(0.14, 0.012, 94.0), _mat_deck_seam, Vector3.ZERO, false, false)
	for gz: int in range(-7, 8):
		var sz: float = float(gz) * 6.0
		_add_box(bay, Vector3(0.0, seam_y, sz), Vector3(47.0, 0.012, 0.14), _mat_deck_seam, Vector3.ZERO, false, false)

	# Runway Centerline Chasing Guide Strips (from shield z = +45.0 straight to Pad 01 z = -1.5)
	_runway_strip_mats.clear()
	var strip_y: float = _hangar_deck_y + 0.016
	for idx: int in range(10):
		var sz: float = 44.0 - float(idx) * 4.8
		var smat: StandardMaterial3D = _make_std_mat(Color(0.24, 0.84, 1.0), 0.0, 0.25, Color(0.20, 0.80, 1.0), 1.35, true)
		_runway_strip_mats.append(smat)
		# Center recessed strip
		_add_box(bay, Vector3(0.0, strip_y, sz), Vector3(0.45, 0.02, 2.4), smat, Vector3.ZERO, false, false)
		# Flanking runway border ticks at x = +-11.2
		_add_box(bay, Vector3(-11.2, strip_y, sz), Vector3(0.28, 0.02, 1.6), smat, Vector3.ZERO, false, false)
		_add_box(bay, Vector3(11.2, strip_y, sz), Vector3(0.28, 0.02, 1.6), smat, Vector3.ZERO, false, false)

	# Continuous subtle runway edge lines + alternating Imperial hazard stripes along x = +-12.6
	for side: float in [-1.0, 1.0]:
		_add_box(bay, Vector3(side * 12.2, strip_y, 18.0), Vector3(0.24, 0.016, 54.0), _mat_hull_light, Vector3.ZERO, false, false)
		for h_idx: int in range(18):
			var hz: float = -6.0 + float(h_idx) * 2.9
			var h_mat: Material = _mat_hazard_yellow if h_idx % 2 == 0 else _mat_hazard_black
			_add_box(bay, Vector3(side * 13.0, strip_y, hz), Vector3(0.85, 0.016, 1.45), h_mat, Vector3(0.0, side * 18.0, 0.0), false, false)

	# Threshold hazard line right inside the Magcon shield mouth (z = +46.0)
	for t_idx: int in range(22):
		var tx: float = -21.0 + float(t_idx) * 2.0
		var t_mat: Material = _mat_hazard_yellow if t_idx % 2 == 0 else _mat_hazard_black
		_add_box(bay, Vector3(tx, strip_y, 46.0), Vector3(1.2, 0.018, 0.9), t_mat, Vector3.ZERO, false, false)

	# Solid Interior Boundary StaticBody3D Colliders (Port Wall, Starboard Wall, Ceiling, Rear Wall)
	# NOTE: NO collider on the +Z shield mouth (z = +47.2) so ships pass straight through!
	_add_collider_box(bay, Vector3(-_hangar_half_w - 1.0, _hangar_mid_y, 0.0), Vector3(2.0, GameConfig.HANGAR_SIZE.y + 2.0, GameConfig.HANGAR_SIZE.z + 2.0))
	_add_collider_box(bay, Vector3(_hangar_half_w + 1.0, _hangar_mid_y, 0.0), Vector3(2.0, GameConfig.HANGAR_SIZE.y + 2.0, GameConfig.HANGAR_SIZE.z + 2.0))
	_add_collider_box(bay, Vector3(0.0, _hangar_ceil_y + 1.0, 0.0), Vector3(GameConfig.HANGAR_SIZE.x + 2.0, 2.0, GameConfig.HANGAR_SIZE.z + 2.0))
	_add_collider_box(bay, Vector3(0.0, _hangar_mid_y, -_hangar_half_l - 1.0), Vector3(GameConfig.HANGAR_SIZE.x + 2.0, GameConfig.HANGAR_SIZE.y + 2.0, 2.0))


# ==============================================================================
# 3. PRIMARY LANDING PAD "PAD 01" (CENTERED AT GameConfig.LANDING_PAD_LOCAL)
# ==============================================================================

func _build_landing_pad_01() -> void:
	var pad: Node3D = Node3D.new()
	pad.name = "LandingPad01"
	pad.position = GameConfig.LANDING_PAD_LOCAL
	add_child(pad)

	var mark_y: float = 0.020

	# Subtle recessed dark metallic landing deck plate (purely flush visual, zero bump)
	_add_cyl(pad, Vector3(0.0, 0.006, 0.0), 11.4, 0.012, _mat_hull_trim, Vector3.ZERO, false, false)

	# Segmented Illuminated Outer Landing Circle (radius = 10.4m, 24 glowing arc segments)
	var outer_segs: int = 24
	var outer_r: float = 10.4
	for i: int in range(outer_segs):
		var a: float = (float(i) / float(outer_segs)) * TAU
		var px: float = sin(a) * outer_r
		var pz: float = cos(a) * outer_r
		_add_box(pad, Vector3(px, mark_y, pz), Vector3(2.25, 0.024, 0.36), _pad_ring_mat, Vector3(0.0, rad_to_deg(a), 0.0), false, false)

	# Inner Precision Alignment Ring (radius = 6.2m, 16 glowing segments)
	var inner_segs: int = 16
	var inner_r: float = 6.2
	for i: int in range(inner_segs):
		var a: float = (float(i) / float(inner_segs)) * TAU
		var px: float = sin(a) * inner_r
		var pz: float = cos(a) * inner_r
		_add_box(pad, Vector3(px, mark_y, pz), Vector3(1.75, 0.022, 0.24), _pad_ring_mat, Vector3(0.0, rad_to_deg(a), 0.0), false, false)

	# Center Imperial Target Crosshair & Forward Alignment Chevron
	_add_box(pad, Vector3(0.0, mark_y, 0.0), Vector3(3.6, 0.020, 0.22), _pad_ring_mat, Vector3.ZERO, false, false)
	_add_box(pad, Vector3(0.0, mark_y, 0.0), Vector3(0.22, 0.020, 3.6), _pad_ring_mat, Vector3.ZERO, false, false)
	# Cardinal alignment tick bars at N/S/E/W
	for dir_vec: Vector3 in [Vector3(0, 0, 8.3), Vector3(0, 0, -8.3), Vector3(8.3, 0, 0), Vector3(-8.3, 0, 0)]:
		var is_z: bool = absf(dir_vec.z) > 1.0
		var sz_bar: Vector3 = Vector3(0.42, 0.022, 2.4) if is_z else Vector3(2.4, 0.022, 0.42)
		_add_box(pad, Vector3(dir_vec.x, mark_y, dir_vec.z), sz_bar, _pad_beacon_mat, Vector3.ZERO, false, false)

	# Crisp Painted Floor Stencil "01" just forward of Pad 01 (facing incoming pilot at z = +12.2)
	var stencil_z: float = 12.2
	# Digit "0" (left of center, x around -1.4)
	_add_box(pad, Vector3(-2.1, mark_y, stencil_z), Vector3(0.32, 0.018, 2.2), _mat_hazard_yellow, Vector3.ZERO, false, false)
	_add_box(pad, Vector3(-0.7, mark_y, stencil_z), Vector3(0.32, 0.018, 2.2), _mat_hazard_yellow, Vector3.ZERO, false, false)
	_add_box(pad, Vector3(-1.4, mark_y, stencil_z - 0.96), Vector3(1.72, 0.018, 0.30), _mat_hazard_yellow, Vector3.ZERO, false, false)
	_add_box(pad, Vector3(-1.4, mark_y, stencil_z + 0.96), Vector3(1.72, 0.018, 0.30), _mat_hazard_yellow, Vector3.ZERO, false, false)
	# Digit "1" (right of center, x around +1.4)
	_add_box(pad, Vector3(1.4, mark_y, stencil_z), Vector3(0.34, 0.018, 2.2), _mat_hazard_yellow, Vector3.ZERO, false, false)
	_add_box(pad, Vector3(1.4, mark_y, stencil_z + 0.96), Vector3(1.3, 0.018, 0.28), _mat_hazard_yellow, Vector3.ZERO, false, false)
	_add_box(pad, Vector3(1.02, mark_y, stencil_z - 0.85), Vector3(0.75, 0.018, 0.28), _mat_hazard_yellow, Vector3(0.0, 28.0, 0.0), false, false)

	# 4 Corner Illuminated Pad Beacon Bollards (at +-11.2m — well outside TIE Phantom wingspan)
	var corners: Array[Vector3] = [
		Vector3(-11.2, 0.0, -11.2),
		Vector3(11.2, 0.0, -11.2),
		Vector3(-11.2, 0.0, 11.2),
		Vector3(11.2, 0.0, 11.2),
	]
	for c: Vector3 in corners:
		_add_box(pad, c + Vector3(0.0, 0.16, 0.0), Vector3(1.15, 0.32, 1.15), _mat_hull_trim, Vector3.ZERO, true)
		_add_box(pad, c + Vector3(0.0, 0.38, 0.0), Vector3(0.78, 0.16, 0.78), _pad_beacon_mat, Vector3.ZERO, false, false)
		# Corner yellow L-bracket floor hazard markings
		var sx: float = -1.0 if c.x > 0.0 else 1.0
		var sz: float = -1.0 if c.z > 0.0 else 1.0
		_add_box(pad, c + Vector3(sx * 1.6, mark_y, 0.0), Vector3(2.2, 0.018, 0.36), _mat_hazard_yellow, Vector3.ZERO, false, false)
		_add_box(pad, c + Vector3(0.0, mark_y, sz * 1.6), Vector3(0.36, 0.018, 2.2), _mat_hazard_yellow, Vector3.ZERO, false, false)


# ==============================================================================
# 4. INTERIOR WALLS, DEATH STAR LIGHT PANELS, CEILING ARCHES & OVERHEAD CRANE
# ==============================================================================

func _build_hangar_walls_ceiling_and_crane() -> void:
	var interior: Node3D = Node3D.new()
	interior.name = "HangarInteriorArchitecture"
	add_child(interior)

	# Smooth dark interior wall cladding & ceiling deck panels
	for side: float in [-1.0, 1.0]:
		_add_box(interior, Vector3(side * (_hangar_half_w + 0.15), _hangar_mid_y, 0.0), Vector3(0.3, GameConfig.HANGAR_SIZE.y, GameConfig.HANGAR_SIZE.z), _mat_hull_dark)
		# Lower armored wainscoting bumper along deck edge
		_add_box(interior, Vector3(side * (_hangar_half_w - 0.35), _hangar_deck_y + 0.65, 0.0), Vector3(0.7, 1.3, 94.0), _mat_hull_trim)

		# Iconic Death Star / Venator Vertical Illuminated Imperial Light Panels
		for bay_idx: int in range(8):
			var bz: float = -36.0 + float(bay_idx) * 10.2
			# Heavy dark pilaster ribs framing each bay
			_add_box(interior, Vector3(side * (_hangar_half_w - 0.55), _hangar_mid_y, bz - 5.1), Vector3(1.1, GameConfig.HANGAR_SIZE.y, 1.5), _mat_hull_mid)

			# Recessed Imperial light panel frame (centered mid-wall, y: -4.5 .. +9.5)
			var panel_x: float = side * (_hangar_half_w - 0.18)
			_add_box(interior, Vector3(panel_x, 2.4, bz), Vector3(0.36, 13.6, 5.2), _mat_hull_trim, Vector3.ZERO, false, false)

			# 2 vertical columns x 6 glowing Imperial horizontal slot bars
			for col_offset: float in [-1.25, 1.25]:
				for row_idx: int in range(6):
					var ly: float = -2.8 + float(row_idx) * 2.05
					_add_box(
						interior,
						Vector3(side * (_hangar_half_w - 0.40), ly, bz + col_offset),
						Vector3(0.14, 1.15, 1.75),
						_mat_wall_light,
						Vector3.ZERO,
						false,
						false
					)

			# Upper Imperial wall telemetry accent strip
			_add_box(interior, Vector3(side * (_hangar_half_w - 0.42), 11.4, bz), Vector3(0.16, 0.36, 4.4), _mat_cyan_glow, Vector3.ZERO, false, false)

	# Dark ceiling backing slab
	_add_box(interior, Vector3(0.0, _hangar_ceil_y + 0.15, 0.0), Vector3(GameConfig.HANGAR_SIZE.x, 0.3, GameConfig.HANGAR_SIZE.z), _mat_hull_dark)

	# Massive Ceiling Arch Ribs & Overhead Gantry Rails (y = +13.3..+15.0, preserving 24m flight clearance)
	for rib_idx: int in range(7):
		var rz: float = -39.0 + float(rib_idx) * 13.0
		# Main transverse ceiling arch beam
		_add_box(interior, Vector3(0.0, _hangar_ceil_y - 0.85, rz), Vector3(47.4, 1.7, 2.2), _mat_hull_mid)
		# Diagonal corner haunch gussets tying ceiling ribs into side walls
		for side: float in [-1.0, 1.0]:
			_add_box(interior, Vector3(side * 21.4, _hangar_ceil_y - 2.2, rz), Vector3(4.8, 1.5, 2.0), _mat_hull_mid, Vector3(0.0, 0.0, side * 38.0))

		# Recessed overhead fluorescent bay light fixtures between ribs
		if rib_idx < 6:
			var lz: float = rz + 6.5
			for lx: float in [-11.5, 0.0, 11.5]:
				_add_box(interior, Vector3(lx, _hangar_ceil_y - 0.22, lz), Vector3(6.8, 0.28, 1.4), _mat_hull_trim, Vector3.ZERO, false, false)
				_add_box(interior, Vector3(lx, _hangar_ceil_y - 0.38, lz), Vector3(5.8, 0.14, 0.85), _mat_ceil_light, Vector3.ZERO, false, false)

	# Longitudinal overhead crane gantry rails along x = +-16.5, y = +12.9
	for side: float in [-1.0, 1.0]:
		_add_box(interior, Vector3(side * 16.5, _hangar_ceil_y - 2.1, -6.0), Vector3(0.9, 1.1, 80.0), _mat_hull_trim)

	# Hanging Overhead Imperial Maintenance Crane (parked high at z = -26.5, y >= +10.2)
	var crane: Node3D = Node3D.new()
	crane.name = "OverheadMaintenanceCrane"
	crane.position = Vector3(0.0, _hangar_ceil_y - 2.7, -26.5)
	interior.add_child(crane)

	# Twin yellow/steel bridge girders spanning the gantry rails
	_add_box(crane, Vector3(0.0, 0.2, -1.1), Vector3(34.0, 1.0, 0.7), _mat_hazard_yellow)
	_add_box(crane, Vector3(0.0, 0.2, 1.1), Vector3(34.0, 1.0, 0.7), _mat_hazard_yellow)
	_add_box(crane, Vector3(0.0, 0.75, 0.0), Vector3(34.5, 0.3, 3.0), _mat_hull_trim)
	# Rolling hoist carriage offset slightly port (x = -4.5)
	_add_box(crane, Vector3(-4.5, -0.5, 0.0), Vector3(4.2, 1.2, 3.2), _mat_hull_mid)
	_add_cyl(crane, Vector3(-4.5, -1.35, 0.0), 0.75, 2.2, _mat_hull_trim, Vector3(90.0, 0.0, 0.0))
	# Tucked magnetic grapple claw assembly (lowest point at local y = -2.2 -> station y = +10.1, well above ship!)
	_add_box(crane, Vector3(-4.5, -1.9, 0.0), Vector3(2.4, 0.5, 1.8), _mat_hull_light)
	_add_box(crane, Vector3(-5.6, -2.25, 0.0), Vector3(0.32, 0.9, 1.2), _mat_hazard_yellow, Vector3(0.0, 0.0, 22.0))
	_add_box(crane, Vector3(-3.4, -2.25, 0.0), Vector3(0.32, 0.9, 1.2), _mat_hazard_yellow, Vector3(0.0, 0.0, -22.0))
	# Crane warning lights
	_add_sphere(crane, Vector3(-15.5, -0.45, 1.5), 0.32, _mat_amber_glow, false)
	_add_sphere(crane, Vector3(15.5, -0.45, 1.5), 0.32, _mat_amber_glow, false)


# ==============================================================================
# 5. GIANT RECESSED REAR IMPERIAL BLAST DOORS (z = -48.0)
# ==============================================================================

func _build_rear_blast_doors() -> void:
	var rear: Node3D = Node3D.new()
	rear.name = "RearImperialBlastDoors"
	rear.position = Vector3(0.0, 0.0, -_hangar_half_l)
	add_child(rear)

	# Main rear bulkhead backing
	_add_box(rear, Vector3(0.0, _hangar_mid_y, -0.3), Vector3(GameConfig.HANGAR_SIZE.x, GameConfig.HANGAR_SIZE.y, 0.6), _mat_hull_dark)

	# Twin flanking armored bunker piers (x: -24..-12 and +12..+24)
	for side: float in [-1.0, 1.0]:
		_add_box(rear, Vector3(side * 18.0, _hangar_mid_y, 0.9), Vector3(12.0, GameConfig.HANGAR_SIZE.y, 1.8), _mat_hull_mid)
		# Upper Hangar Control Room illuminated observation window bays
		_add_box(rear, Vector3(side * 18.0, 6.5, 1.85), Vector3(8.6, 3.2, 0.25), _mat_hull_trim, Vector3.ZERO, false, false)
		_add_box(rear, Vector3(side * 18.0, 6.5, 2.00), Vector3(7.6, 1.9, 0.14), _mat_window_warm, Vector3.ZERO, false, false)

	# Giant recessed interlocking twin blast door leaves (width = 24m, height = 18m)
	for side: float in [-1.0, 1.0]:
		_add_box(rear, Vector3(side * 5.95, _hangar_deck_y + 9.0, 0.35), Vector3(11.7, 18.0, 0.7), _mat_hull_light)
		# Horizontal heavy blast ribs
		for r_idx: int in range(4):
			var ry: float = _hangar_deck_y + 2.8 + float(r_idx) * 4.2
			_add_box(rear, Vector3(side * 5.95, ry, 0.85), Vector3(10.8, 1.1, 0.55), _mat_hull_mid)
		# Diagonal Imperial chevron armor braces
		_add_box(rear, Vector3(side * 5.2, _hangar_deck_y + 9.0, 1.0), Vector3(1.2, 13.0, 0.45), _mat_hull_trim, Vector3(0.0, 0.0, side * 18.0))

	# Center vertical blast door seam & heavy hydraulic locking bolts
	_add_box(rear, Vector3(0.0, _hangar_deck_y + 9.0, 0.72), Vector3(0.32, 18.0, 0.5), _mat_hull_trim)
	for bolt_idx: int in range(3):
		var by: float = _hangar_deck_y + 4.5 + float(bolt_idx) * 4.5
		_add_box(rear, Vector3(0.0, by, 1.1), Vector3(2.8, 0.9, 0.6), _mat_hull_dark)
		_add_box(rear, Vector3(0.0, by, 1.45), Vector3(1.2, 0.28, 0.12), _mat_red_glow, Vector3.ZERO, false, false)

	# Heavy lintel header above blast doors with amber lock-status indicator bar
	_add_box(rear, Vector3(0.0, _hangar_deck_y + 19.2, 1.05), Vector3(26.0, 2.6, 2.1), _mat_hull_trim)
	_add_box(rear, Vector3(0.0, _hangar_deck_y + 18.6, 2.15), Vector3(18.0, 0.48, 0.16), _mat_amber_glow, Vector3.ZERO, false, false)


# ==============================================================================
# 6. WALKABLE ELEVATED OBSERVATION CATWALK & 22-DEG SLOPED RAMP (COLLIDERS!)
# ==============================================================================

func _build_observation_catwalk_and_ramp() -> void:
	var cw: Node3D = Node3D.new()
	cw.name = "ObservationCatwalkAndRamp"
	add_child(cw)

	var slab_t: float = 0.36
	var slab_center_y: float = _catwalk_top_y - slab_t * 0.5

	# Exact 22-degree walkable ramp geometry:
	# Bottom meets hangar deck flush at z = -4.0 (y = -11.0), right beside Pad 01!
	# Top meets starboard catwalk flush at z = z_top = -12.9103 (y = -7.4)!
	var slope_rad: float = deg_to_rad(RAMP_ANGLE_DEG)
	var ramp_run: float = CATWALK_HEIGHT / tan(slope_rad)       # 8.9103m
	var ramp_slope_len: float = CATWALK_HEIGHT / sin(slope_rad) # 9.6101m
	var ramp_z_bot: float = -4.0
	var ramp_z_top: float = ramp_z_bot - ramp_run               # -12.9103m
	var ramp_x_center: float = 20.5
	var ramp_w: float = 5.4

	# A. Main Starboard Elevated Observation Platform (x: +17.2..+23.6, z: -42.0..ramp_z_top)
	var main_z_back: float = -42.0
	var main_len: float = ramp_z_top - main_z_back
	var main_z_mid: float = (main_z_back + ramp_z_top) * 0.5
	_add_box(cw, Vector3(20.4, slab_center_y, main_z_mid), Vector3(6.4, slab_t, main_len), _mat_catwalk_grate, Vector3.ZERO, true)
	# Subtle illuminated cyan floor edge trim along the observation deck overhang
	_add_box(cw, Vector3(17.28, _catwalk_top_y - 0.14, main_z_mid), Vector3(0.14, 0.14, main_len), _mat_cyan_glow, Vector3.ZERO, false, false)

	# B. L-Shaped Rear Overlook Terrace (x: -8.0..+17.2, z: -42.0..-36.8)
	# Gives an unobstructed panoramic view down over the parked TIE Phantom AND straight out the Magcon shield!
	var rear_w: float = 25.2
	var rear_x_mid: float = 4.6
	var rear_d: float = 5.2
	var rear_z_mid: float = -39.4
	_add_box(cw, Vector3(rear_x_mid, slab_center_y, rear_z_mid), Vector3(rear_w, slab_t, rear_d), _mat_catwalk_grate, Vector3.ZERO, true)
	_add_box(cw, Vector3(rear_x_mid, _catwalk_top_y - 0.14, -36.86), Vector3(rear_w, 0.14, 0.14), _mat_cyan_glow, Vector3.ZERO, false, false)

	# C. Heavy Imperial Support Stanchions beneath the catwalk & rear terrace
	var stanchion_h: float = CATWALK_HEIGHT - slab_t
	var stanchion_y: float = _hangar_deck_y + stanchion_h * 0.5
	for sz: float in [-14.0, -25.0, -37.2]:
		_add_box(cw, Vector3(17.7, stanchion_y, sz), Vector3(0.55, stanchion_h, 0.55), _mat_hull_trim, Vector3.ZERO, true)
	for sx: float in [-7.4, 1.5, 10.0]:
		_add_box(cw, Vector3(sx, stanchion_y, -37.2), Vector3(0.55, stanchion_h, 0.55), _mat_hull_trim, Vector3.ZERO, true)

	# D. Smooth 22-Degree Walkable Sloped Ramp (exact flush top plane from y=-11.0 -> y=-7.4)
	var p_top: Vector3 = Vector3(ramp_x_center, _catwalk_top_y, ramp_z_top)
	var p_bot: Vector3 = Vector3(ramp_x_center, _hangar_deck_y, ramp_z_bot)
	var p_mid: Vector3 = (p_top + p_bot) * 0.5
	var ramp_normal: Vector3 = Vector3(0.0, cos(slope_rad), sin(slope_rad))
	var ramp_t: float = 0.34
	var ramp_center: Vector3 = p_mid - ramp_normal * (ramp_t * 0.5)
	_add_box(
		cw,
		ramp_center,
		Vector3(ramp_w, ramp_t, ramp_slope_len + 0.30),
		_mat_catwalk_grate,
		Vector3(RAMP_ANGLE_DEG, 0.0, 0.0),
		true
	)

	# Solid wedge under-apron beneath ramp for clean architectural solidity
	_add_box(cw, Vector3(ramp_x_center, _hangar_deck_y + 0.85, ramp_z_top + 1.6), Vector3(ramp_w - 0.3, 1.7, 3.0), _mat_hull_trim)

	# Illuminated ramp guide chevrons on the deck floor right at the foot of the ramp
	var chev_y: float = _hangar_deck_y + 0.02
	for c_idx: int in range(3):
		var cz: float = ramp_z_bot + 0.9 + float(c_idx) * 1.15
		_add_box(cw, Vector3(ramp_x_center - 0.65, chev_y, cz), Vector3(1.5, 0.018, 0.22), _mat_cyan_glow, Vector3(0.0, -28.0, 0.0), false, false)
		_add_box(cw, Vector3(ramp_x_center + 0.65, chev_y, cz), Vector3(1.5, 0.018, 0.22), _mat_cyan_glow, Vector3(0.0, 28.0, 0.0), false, false)

	# E. Safety Railings (with clean StaticBody3D barriers so pilot can lean out safely!)
	# 1. Inner edge of main starboard catwalk (x = +17.32, z: -36.8..ramp_z_top)
	_add_railing_segment(cw, Vector3(17.32, _catwalk_top_y, -36.8), Vector3(17.32, _catwalk_top_y, ramp_z_top))
	# 1b. Short corner transition cap connecting main catwalk edge into ramp inner edge
	_add_railing_segment(cw, Vector3(17.32, _catwalk_top_y, ramp_z_top), Vector3(17.92, _catwalk_top_y, ramp_z_top))
	# 2. Front edge of rear overlook terrace (z = -36.92, x: -7.9..+17.32)
	_add_railing_segment(cw, Vector3(-7.9, _catwalk_top_y, -36.92), Vector3(17.32, _catwalk_top_y, -36.92))
	# 3. Port end cap of rear overlook terrace (x = -7.88, z: -41.9..-36.92)
	_add_railing_segment(cw, Vector3(-7.88, _catwalk_top_y, -41.9), Vector3(-7.88, _catwalk_top_y, -36.92))
	# 4. Rear edge of rear overlook terrace (z = -41.88, x: -7.9..+23.5)
	_add_railing_segment(cw, Vector3(-7.9, _catwalk_top_y, -41.88), Vector3(23.5, _catwalk_top_y, -41.88))

	# 5. Sloped inner safety railing along the 22-degree ramp (x = +17.92)
	var rail_h: float = 1.08
	var rail_mid_pos: Vector3 = Vector3(17.92, p_mid.y + rail_h * 0.5, p_mid.z)
	# Top & mid sloped handrails
	_add_box(cw, Vector3(17.92, p_mid.y + rail_h, p_mid.z), Vector3(0.10, 0.09, ramp_slope_len), _mat_hull_light, Vector3(RAMP_ANGLE_DEG, 0.0, 0.0))
	_add_box(cw, Vector3(17.92, p_mid.y + rail_h * 0.52, p_mid.z), Vector3(0.08, 0.07, ramp_slope_len), _mat_hull_mid, Vector3(RAMP_ANGLE_DEG, 0.0, 0.0))
	_add_box(cw, Vector3(17.92, p_mid.y + 0.14, p_mid.z), Vector3(0.08, 0.10, ramp_slope_len), _mat_cyan_glow, Vector3(RAMP_ANGLE_DEG, 0.0, 0.0), false, false)
	# Vertical posts along ramp
	for p_idx: int in range(5):
		var frac: float = float(p_idx) / 4.0
		var post_base: Vector3 = p_bot.lerp(p_top, frac)
		_add_box(cw, Vector3(17.92, post_base.y + rail_h * 0.5, post_base.z), Vector3(0.10, rail_h, 0.10), _mat_hull_trim)
	# Sloped railing collider
	_add_collider_box(cw, rail_mid_pos, Vector3(0.18, rail_h, ramp_slope_len), Vector3(RAMP_ANGLE_DEG, 0.0, 0.0))

	# F. Observation Deck Tactical Control Console (up on the catwalk overlooking Pad 01)
	var obs_con: Vector3 = Vector3(19.2, _catwalk_top_y, -39.4)
	_add_box(cw, obs_con + Vector3(0.0, 0.55, 0.0), Vector3(2.8, 1.1, 1.15), _mat_hull_mid, Vector3.ZERO, true)
	_add_box(cw, obs_con + Vector3(0.0, 1.18, 0.12), Vector3(2.4, 0.24, 0.72), _mat_hull_trim, Vector3(24.0, 0.0, 0.0))
	_add_box(cw, obs_con + Vector3(0.0, 1.24, 0.18), Vector3(2.1, 0.06, 0.48), _mat_cyan_glow, Vector3(24.0, 0.0, 0.0), false, false)


func _add_railing_segment(parent: Node3D, start_pt: Vector3, end_pt: Vector3) -> void:
	var diff: Vector3 = end_pt - start_pt
	var seg_len: float = diff.length()
	if seg_len < 0.05:
		return
	var mid: Vector3 = (start_pt + end_pt) * 0.5
	var yaw_deg: float = rad_to_deg(atan2(diff.x, diff.z))
	var rail_h: float = 1.08

	# Top handrail, middle guard bar, kickplate, and subtle cyan base line
	_add_box(parent, Vector3(mid.x, mid.y + rail_h, mid.z), Vector3(0.10, 0.09, seg_len), _mat_hull_light, Vector3(0.0, yaw_deg, 0.0))
	_add_box(parent, Vector3(mid.x, mid.y + rail_h * 0.54, mid.z), Vector3(0.07, 0.07, seg_len), _mat_hull_mid, Vector3(0.0, yaw_deg, 0.0))
	_add_box(parent, Vector3(mid.x, mid.y + 0.11, mid.z), Vector3(0.08, 0.18, seg_len), _mat_hull_trim, Vector3(0.0, yaw_deg, 0.0))

	# Vertical stanchion posts every ~2.6m
	var post_count: int = maxi(2, int(ceil(seg_len / 2.6)) + 1)
	for i: int in range(post_count):
		var frac: float = float(i) / float(post_count - 1)
		var pt: Vector3 = start_pt.lerp(end_pt, frac)
		_add_box(parent, Vector3(pt.x, pt.y + rail_h * 0.5, pt.z), Vector3(0.10, rail_h, 0.10), _mat_hull_trim)

	# Clean solid safety railing collider
	_add_collider_box(parent, Vector3(mid.x, mid.y + rail_h * 0.5, mid.z), Vector3(0.18, rail_h, seg_len), Vector3(0.0, yaw_deg, 0.0))


# ==============================================================================
# 7. ATMOSPHERIC HANGAR PROPS (CRATES, FUEL CELLS, CONSOLE & DROID, COLLIDERS)
# ==============================================================================

func _build_hangar_props() -> void:
	var props: Node3D = Node3D.new()
	props.name = "HangarProps"
	add_child(props)

	# 1. Imperial Armored Cargo Crate Stacks (tucked neatly along port wall & forward starboard bay)
	_build_crate_stack(props, Vector3(-20.4, _hangar_deck_y, -28.0), 8.0)
	_build_crate_stack(props, Vector3(-20.6, _hangar_deck_y, 10.0), -12.0)
	_build_crate_stack(props, Vector3(-19.5, _hangar_deck_y, -40.5), 4.0)
	_build_crate_stack(props, Vector3(20.6, _hangar_deck_y, 16.0), -6.0)

	# 2. Glowing Blue / Amber Tibanna & Ion Power Fuel Cell Racks
	_build_fuel_cell_rack(props, Vector3(-21.2, _hangar_deck_y, -11.5), 0.0, true)
	_build_fuel_cell_rack(props, Vector3(-21.2, _hangar_deck_y, 24.5), 0.0, false)
	_build_fuel_cell_rack(props, Vector3(21.2, _hangar_deck_y, 28.0), 180.0, true)

	# 3. Pad 01 Ground Crew Diagnostic Console Terminal (port-side beside Pad 01, x = -15.4, z = -12.5)
	_build_diagnostic_terminal(props, Vector3(-15.4, _hangar_deck_y, -12.5), 72.0)

	# 4. Docked Imperial Maintenance Power Droid & Diagnostic Arm beside Pad 01 (x = -14.8, z = -16.8)
	_build_maintenance_droid(props, Vector3(-14.8, _hangar_deck_y, -16.8), 38.0)
	# Second utility droid tucked near the starboard ramp entrance
	_build_maintenance_droid(props, Vector3(15.2, _hangar_deck_y, -6.8), -125.0)


func _build_crate_stack(parent: Node3D, base_pos: Vector3, yaw_deg: float) -> void:
	var grp: Node3D = Node3D.new()
	grp.position = base_pos
	grp.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	parent.add_child(grp)

	# Bottom row: 2 heavy Imperial armored containers
	_add_box(grp, Vector3(-1.15, 0.95, 0.0), Vector3(2.1, 1.9, 2.8), _mat_crate_steel, Vector3.ZERO, true)
	_add_box(grp, Vector3(-1.15, 1.25, 1.42), Vector3(1.5, 0.24, 0.08), _mat_hazard_yellow, Vector3.ZERO, false, false)

	_add_box(grp, Vector3(1.25, 0.85, 0.35), Vector3(2.2, 1.7, 2.3), _mat_crate_olive, Vector3.ZERO, true)
	_add_box(grp, Vector3(1.25, 1.72, 0.35), Vector3(2.26, 0.14, 2.36), _mat_hull_trim)

	# Upper stacked crate
	_add_box(grp, Vector3(-0.35, 2.55, 0.10), Vector3(1.85, 1.3, 2.0), _mat_crate_olive, Vector3(0.0, 14.0, 0.0), true)
	_add_box(grp, Vector3(-0.35, 2.85, 1.12), Vector3(1.1, 0.18, 0.08), _mat_amber_glow, Vector3(0.0, 14.0, 0.0), false, false)


func _build_fuel_cell_rack(parent: Node3D, base_pos: Vector3, yaw_deg: float, is_cyan: bool) -> void:
	var rack: Node3D = Node3D.new()
	rack.position = base_pos
	rack.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	parent.add_child(rack)

	var glow_mat: StandardMaterial3D = _mat_cyan_glow if is_cyan else _mat_amber_glow
	# Heavy steel pallet base & upper manifold frame
	_add_box(rack, Vector3(0.0, 0.22, 0.0), Vector3(2.1, 0.44, 5.2), _mat_hull_trim, Vector3.ZERO, true)
	_add_box(rack, Vector3(0.0, 3.05, 0.0), Vector3(2.0, 0.32, 5.0), _mat_hull_mid)
	_add_collider_box(rack, Vector3(0.0, 1.7, 0.0), Vector3(2.0, 3.0, 5.0))

	# 3 pressurized vertical fuel cylinders with glowing energy core rings
	for idx: int in range(3):
		var cz: float = -1.6 + float(idx) * 1.6
		_add_cyl(rack, Vector3(0.0, 1.68, cz), 0.62, 2.55, _mat_hull_light)
		_add_cyl(rack, Vector3(0.0, 1.68, cz), 0.66, 0.95, glow_mat, Vector3.ZERO, false, false)
		_add_cyl(rack, Vector3(0.0, 2.42, cz), 0.68, 0.18, _mat_hull_trim)
		_add_cyl(rack, Vector3(0.0, 0.94, cz), 0.68, 0.18, _mat_hull_trim)


func _build_diagnostic_terminal(parent: Node3D, base_pos: Vector3, yaw_deg: float) -> void:
	var term: Node3D = Node3D.new()
	term.position = base_pos
	term.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	parent.add_child(term)

	# Imperial pedestal console with angled glowing diagnostic screen
	_add_box(term, Vector3(0.0, 0.12, 0.0), Vector3(2.2, 0.24, 1.4), _mat_hull_trim, Vector3.ZERO, true)
	_add_box(term, Vector3(0.0, 0.72, -0.1), Vector3(1.85, 1.0, 0.95), _mat_hull_mid, Vector3.ZERO, true)
	_add_box(term, Vector3(0.0, 1.32, 0.06), Vector3(1.75, 0.24, 0.78), _mat_hull_dark, Vector3(26.0, 0.0, 0.0))
	_add_box(term, Vector3(-0.35, 1.39, 0.10), Vector3(0.95, 0.06, 0.48), _mat_cyan_glow, Vector3(26.0, 0.0, 0.0), false, false)
	_add_box(term, Vector3(0.45, 1.39, 0.10), Vector3(0.42, 0.06, 0.44), _mat_amber_glow, Vector3(26.0, 0.0, 0.0), false, false)
	# Tall rear upright telemetry display hood
	_add_box(term, Vector3(0.0, 1.95, -0.42), Vector3(1.65, 1.1, 0.22), _mat_hull_trim, Vector3.ZERO, true)
	_add_box(term, Vector3(0.0, 1.96, -0.28), Vector3(1.38, 0.80, 0.08), _mat_cyan_glow, Vector3.ZERO, false, false)


func _build_maintenance_droid(parent: Node3D, base_pos: Vector3, yaw_deg: float) -> void:
	var droid: Node3D = Node3D.new()
	droid.position = base_pos
	droid.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	parent.add_child(droid)

	# Classic boxy Imperial GNK / power-maintenance droid silhouette with glowing visor
	_add_box(droid, Vector3(-0.26, 0.24, 0.0), Vector3(0.24, 0.48, 0.42), _mat_hull_trim)
	_add_box(droid, Vector3(0.26, 0.24, 0.0), Vector3(0.24, 0.48, 0.42), _mat_hull_trim)
	_add_box(droid, Vector3(0.0, 0.96, 0.0), Vector3(0.88, 1.05, 0.74), _mat_hull_mid, Vector3.ZERO, true)
	_add_box(droid, Vector3(0.0, 0.96, 0.0), Vector3(0.94, 0.14, 0.80), _mat_hull_trim)
	# Top diagnostics sensor head & glowing amber optic slit
	_add_box(droid, Vector3(0.0, 1.56, 0.0), Vector3(0.72, 0.22, 0.60), _mat_hull_light)
	_add_box(droid, Vector3(0.0, 1.18, 0.39), Vector3(0.46, 0.14, 0.08), _droid_eye_mat, Vector3.ZERO, false, false)
	# Compact side power conduit coil
	_add_cyl(droid, Vector3(0.50, 0.96, -0.06), 0.14, 0.56, _mat_cyan_glow, Vector3.ZERO, false, false)
	# Short antenna whip
	_add_cyl(droid, Vector3(-0.22, 1.88, -0.14), 0.03, 0.48, _mat_hull_light)


# ==============================================================================
# 8. PASS-THROUGH MAGCON HANGAR SHIELD & 8 GLOWING EMITTER PYLONS (NO COLLIDER!)
# ==============================================================================

func _build_magcon_shield_and_emitters() -> void:
	var shield_root: Node3D = Node3D.new()
	shield_root.name = "MagconHangarShield"
	add_child(shield_root)

	# Load the Star Wars Venator / Invisible Hand Magcon shield shader
	var shield_shader: Shader = ResourceLoader.load(HANGAR_SHIELD_SHADER_PATH) as Shader
	_shield_mat = ShaderMaterial.new()
	if shield_shader != null:
		_shield_mat.shader = shield_shader
	_shield_mat.set_shader_parameter("ship_world_pos", Vector3(0.0, -9999.0, 0.0))
	_shield_mat.set_shader_parameter("ripple_strength", 0.0)
	_shield_mat.set_shader_parameter("shield_color", Vector3(0.14, 0.68, 1.25))
	_shield_mat.set_shader_parameter("rim_color", Vector3(0.45, 0.95, 1.65))

	# Full 48m x 26m Magcon containment curtain at z = +47.2 — ZERO physics collider!
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(GameConfig.HANGAR_SIZE.x, GameConfig.HANGAR_SIZE.y)

	var shield_mi: MeshInstance3D = MeshInstance3D.new()
	shield_mi.name = "MagconShieldCurtain"
	shield_mi.mesh = quad
	shield_mi.material_override = _shield_mat
	shield_mi.position = Vector3(0.0, _hangar_mid_y, SHIELD_LOCAL_Z)
	shield_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	shield_mi.extra_cull_margin = 12.0
	shield_root.add_child(shield_mi)

	# 8 Glowing Vertical Shield-Generator Emitter Pylons (4 port + 4 starboard framing z = +47.2)
	var pylon_ys: Array[float] = [-7.1, -1.1, 5.1, 11.1]
	for side: float in [-1.0, 1.0]:
		var px: float = side * (_hangar_half_w - 0.38)
		# Continuous vertical emitter channel rail
		_add_box(shield_root, Vector3(side * (_hangar_half_w - 0.16), _hangar_mid_y, SHIELD_LOCAL_Z), Vector3(0.32, GameConfig.HANGAR_SIZE.y, 1.5), _mat_hull_trim)
		for py: float in pylon_ys:
			# Armored emitter housing block
			_add_box(shield_root, Vector3(px, py, SHIELD_LOCAL_Z), Vector3(0.75, 4.2, 1.85), _mat_hull_mid)
			# Glowing electric cyan emitter bar projecting directly into the shield edge
			_add_box(shield_root, Vector3(px - side * 0.36, py, SHIELD_LOCAL_Z), Vector3(0.18, 3.3, 0.52), _mat_cyan_glow, Vector3.ZERO, false, false)

	# Overhead lintel & flush floor emitter strips closing the 4-sided Magcon frame
	_add_box(shield_root, Vector3(0.0, _hangar_ceil_y - 0.18, SHIELD_LOCAL_Z), Vector3(GameConfig.HANGAR_SIZE.x, 0.36, 1.2), _mat_hull_trim)
	_add_box(shield_root, Vector3(0.0, _hangar_ceil_y - 0.36, SHIELD_LOCAL_Z), Vector3(GameConfig.HANGAR_SIZE.x - 1.2, 0.16, 0.42), _mat_cyan_glow, Vector3.ZERO, false, false)
	_add_box(shield_root, Vector3(0.0, _hangar_deck_y + 0.025, SHIELD_LOCAL_Z), Vector3(GameConfig.HANGAR_SIZE.x - 1.2, 0.035, 0.48), _mat_cyan_glow, Vector3.ZERO, false, false)


# ==============================================================================
# 9. BALANCED INTERIOR BAY LIGHTING (TUNED FOR LOW-BLOOM WORLD ENVIRONMENT)
# ==============================================================================

func _build_interior_lighting() -> void:
	var lights: Node3D = Node3D.new()
	lights.name = "HangarInteriorLights"
	add_child(lights)

	# 4 Overhead bay lights along the centerline
	_add_omni(lights, "BayLightForward", Vector3(0.0, 11.6, 32.0), Color(0.58, 0.84, 1.0), 4.2, 48.0)
	_add_omni(lights, "BayLightRunway", Vector3(0.0, 11.6, 9.0), Color(0.84, 0.91, 1.0), 4.0, 48.0)
	_add_omni(lights, "BayLightPad01Key", Vector3(0.0, 11.8, -14.0), Color(0.95, 0.97, 1.0), 7.2, 56.0)
	_add_omni(lights, "BayLightRearOverlook", Vector3(4.0, 10.6, -34.0), Color(0.96, 0.88, 0.78), 4.2, 48.0)

	# Cool cyan Magcon shield spill light right inside the mouth
	_add_omni(lights, "ShieldSpillLight", Vector3(0.0, 1.5, 44.0), Color(0.20, 0.74, 1.0), 4.4, 38.0)

	# Subtle warm deck-level work accents near Pad 01, diagnostic console & starboard ramp
	_add_omni(lights, "Pad01DeckFill", Vector3(-7.5, _hangar_deck_y + 2.6, -10.5), Color(0.90, 0.94, 1.0), 2.8, 28.0)
	_add_omni(lights, "PortCrewAccent", Vector3(-16.5, _hangar_deck_y + 3.2, -14.0), Color(1.0, 0.78, 0.48), 2.2, 24.0)
	_add_omni(lights, "StarboardCatwalkAccent", Vector3(19.5, _catwalk_top_y + 3.2, -20.0), Color(0.75, 0.90, 1.0), 2.4, 26.0)


func _add_omni(
	parent: Node3D,
	light_name: String,
	pos: Vector3,
	col: Color,
	energy: float,
	omni_r: float
) -> OmniLight3D:
	var light: OmniLight3D = OmniLight3D.new()
	light.name = light_name
	light.position = pos
	light.light_color = col
	light.light_energy = energy
	light.omni_range = omni_r
	light.omni_attenuation = 1.15
	light.shadow_enabled = false
	parent.add_child(light)
	return light


# ==============================================================================
# 10. PUBLIC API
# ==============================================================================

func update_station(
	delta: float,
	ship_pos: Vector3,
	player_pos: Vector3,
	gear_deployed: bool
) -> Dictionary:
	_elapsed += delta

	# 1. Rotate dorsal command tower radar/comms dish
	if _comms_dish_pivot != null:
		_comms_dish_pivot.rotate_y(delta * 0.42)

	# 2. Sequential chasing exterior approach guide strobes (far -> hangar mouth)
	var strobe_count: int = _approach_strobe_mats.size()
	for i: int in range(strobe_count):
		var phase: float = fposmod(_elapsed * 2.2 - float(i) * 0.14, 1.0)
		var pulse: float = pow(maxf(0.0, 1.0 - absf(phase - 0.16) * 4.2), 2.0)
		var mat: StandardMaterial3D = _approach_strobe_mats[i]
		mat.emission_energy_multiplier = 0.65 + 1.95 * pulse

	# 3. Sequential interior deck runway lead-in strips
	var strip_count: int = _runway_strip_mats.size()
	for i: int in range(strip_count):
		var r_phase: float = fposmod(_elapsed * 1.8 - float(i) * 0.11, 1.0)
		var r_pulse: float = pow(maxf(0.0, 1.0 - absf(r_phase - 0.18) * 3.8), 2.0)
		_runway_strip_mats[i].emission_energy_multiplier = 0.55 + 1.10 * r_pulse

	# 4. Blink exterior navigation beacons, reactor core & droid visor
	var nav_wave: float = 0.5 + 0.5 * sin(_elapsed * 3.2)
	if _nav_beacon_red_mat != null:
		_nav_beacon_red_mat.emission_energy_multiplier = 0.75 + 1.65 * pow(nav_wave, 3.0)
	if _nav_beacon_white_mat != null:
		var white_wave: float = 0.5 + 0.5 * sin(_elapsed * 3.2 + PI)
		_nav_beacon_white_mat.emission_energy_multiplier = 0.75 + 1.45 * pow(white_wave, 3.0)
	if _reactor_glow_mat != null:
		_reactor_glow_mat.emission_energy_multiplier = 1.45 + 0.25 * sin(_elapsed * 2.4)
	if _droid_eye_mat != null:
		_droid_eye_mat.emission_energy_multiplier = 0.95 + 0.65 * (0.5 + 0.5 * sin(_elapsed * 5.0))

	# 5. Transform ship into SpaceStation local coordinates
	var local_ship: Vector3 = to_local(ship_pos)
	var local_player: Vector3 = to_local(player_pos)

	# Detect exact shield plane crossing at local z = SHIELD_LOCAL_Z (47.2) inside opening
	var shield_crossed_now: bool = false
	if _has_prev_ship_pos:
		var prev_side: float = _prev_ship_local.z - SHIELD_LOCAL_Z
		var curr_side: float = local_ship.z - SHIELD_LOCAL_Z
		if (prev_side > 0.0 and curr_side <= 0.0) or (prev_side <= 0.0 and curr_side > 0.0):
			var denom: float = curr_side - prev_side
			var t: float = clampf(-prev_side / denom, 0.0, 1.0) if absf(denom) > 0.0001 else 0.5
			var cross_pt: Vector3 = _prev_ship_local.lerp(local_ship, t)
			if (
				absf(cross_pt.x) <= _hangar_half_w
				and cross_pt.y >= _hangar_deck_y
				and cross_pt.y <= _hangar_ceil_y
			):
				shield_crossed_now = true
				_shield_ripple_boost = 1.0

	_prev_ship_local = local_ship
	_has_prev_ship_pos = true

	# Decay pass-through ripple boost smoothly
	_shield_ripple_boost = maxf(0.0, _shield_ripple_boost - delta * 0.92)

	# 6. Update Magcon shield ripple shader uniforms (reacts to ship, or walking pilot if closer)
	if _shield_mat != null:
		var ship_shield_dist: float = _dist_to_shield_opening(local_ship)
		var player_shield_dist: float = _dist_to_shield_opening(local_player)
		var active_world_pos: Vector3 = ship_pos
		var active_dist: float = ship_shield_dist
		if player_shield_dist < ship_shield_dist and player_shield_dist < SHIELD_RIPPLE_RANGE:
			active_world_pos = player_pos
			active_dist = player_shield_dist

		var prox_strength: float = clampf(1.0 - active_dist / SHIELD_RIPPLE_RANGE, 0.0, 1.0)
		var final_ripple: float = clampf(maxf(prox_strength, _shield_ripple_boost), 0.0, 1.0)
		_shield_mat.set_shader_parameter("ship_world_pos", active_world_pos)
		_shield_mat.set_shader_parameter("ripple_strength", final_ripple)

	# 7. Compute hangar containment, approach zone, and Pad 01 alignment metrics
	var in_hangar: bool = (
		absf(local_ship.x) <= _hangar_half_w - 0.5
		and local_ship.y >= _hangar_deck_y - 1.5
		and local_ship.y <= _hangar_ceil_y - 0.2
		and local_ship.z >= -_hangar_half_l + 0.5
		and local_ship.z <= SHIELD_LOCAL_Z
	)

	var entrance_local: Vector3 = Vector3(0.0, _hangar_mid_y, SHIELD_LOCAL_Z)
	var in_approach: bool = in_hangar or local_ship.distance_to(entrance_local) <= APPROACH_TRIGGER_DIST

	var pad_local_offset: Vector3 = local_ship - GameConfig.LANDING_PAD_LOCAL
	var altitude_above_deck: float = local_ship.y - _hangar_deck_y
	var horiz_pad_dist: float = Vector2(pad_local_offset.x, pad_local_offset.z).length()
	var alignment_ok: bool = in_hangar and horiz_pad_dist <= PAD_ALIGN_RADIUS

	# 8. Animate Pad 01 beacons & rings (pulsing warm amber -> crisp emerald green when aligned)
	var target_green: float = 1.0 if alignment_ok else 0.0
	_pad_green_blend = lerpf(_pad_green_blend, target_green, clampf(delta * 5.5, 0.0, 1.0))

	var amber_col: Color = Color(1.0, 0.62, 0.14)
	var emerald_col: Color = Color(0.16, 1.0, 0.46)
	var pad_col: Color = amber_col.lerp(emerald_col, _pad_green_blend)

	var pulse_speed: float = 4.6 if (alignment_ok and gear_deployed) else 2.8
	var pad_pulse: float = 0.80 + 0.20 * sin(_elapsed * pulse_speed)

	if _pad_beacon_mat != null:
		_pad_beacon_mat.albedo_color = pad_col
		_pad_beacon_mat.emission = pad_col
		_pad_beacon_mat.emission_energy_multiplier = (1.55 if not alignment_ok else 1.78) * pad_pulse
	if _pad_ring_mat != null:
		_pad_ring_mat.albedo_color = pad_col
		_pad_ring_mat.emission = pad_col
		_pad_ring_mat.emission_energy_multiplier = (1.18 if not alignment_ok else 1.52) * pad_pulse

	# 9. World-space pad transform vectors
	var pad_global_pos: Vector3 = to_global(GameConfig.LANDING_PAD_LOCAL)
	var pad_forward: Vector3 = global_transform.basis.z.normalized()
	var pad_up: Vector3 = global_transform.basis.y.normalized()

	return {
		"in_approach": in_approach,
		"in_hangar": in_hangar,
		"shield_crossed_now": shield_crossed_now,
		"pad_global_pos": pad_global_pos,
		"pad_forward": pad_forward,
		"pad_up": pad_up,
		"altitude_above_deck": altitude_above_deck,
		"pad_local_offset": pad_local_offset,
		"alignment_ok": alignment_ok,
	}


func _dist_to_shield_opening(local_pt: Vector3) -> float:
	var clamped_x: float = clampf(local_pt.x, -_hangar_half_w, _hangar_half_w)
	var clamped_y: float = clampf(local_pt.y, _hangar_deck_y, _hangar_ceil_y)
	var nearest_on_shield: Vector3 = Vector3(clamped_x, clamped_y, SHIELD_LOCAL_Z)
	return local_pt.distance_to(nearest_on_shield)


func get_pad_global_transform() -> Transform3D:
	if _pad_marker != null:
		return _pad_marker.global_transform
	return Transform3D(global_transform.basis.orthonormalized(), to_global(GameConfig.LANDING_PAD_LOCAL))


func get_station_position() -> Vector3:
	return global_position
