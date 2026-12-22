class_name TargetArena
extends Node3D

const ALERT_DISTANCE: float = 550.0
const WAVE_BREATHER_TIME: float = 2.5
const AMBUSH_BONUS_POINTS: int = 200
const AMBUSH_DAMAGE_MULT: float = 1.35

class TargetEntity:
	var id: String
	var display_name: String
	var kind: int
	var root: Node3D
	var anim_node: Node3D
	var shield_mesh: MeshInstance3D
	var shield_mat: StandardMaterial3D
	var alert_mat: StandardMaterial3D
	var hull_mats: Array[StandardMaterial3D] = []
	var hull_base_colors: Array[Color] = []

	var world_pos: Vector3
	var prev_pos: Vector3
	var velocity: Vector3 = Vector3.ZERO
	var home_pos: Vector3

	var hp: float
	var max_hp: float
	var shields: float
	var max_shields: float
	var base_points: int
	var hit_radius: float
	var alerted: bool = false
	var alive: bool = true

	var phase: float = 0.0
	var orbit_radius_x: float = 0.0
	var orbit_radius_y: float = 0.0
	var orbit_radius_z: float = 0.0
	var orbit_speed: float = 0.45

	var hit_flash_timer: float = 0.0
	var shield_flash_timer: float = 0.0

var _targets: Array[TargetEntity] = []
var _anchor_center: Vector3 = Vector3.ZERO
var _wave: int = 1
var _total_wave_count: int = 0
var _wave_delay_timer: float = 0.0
var _id_counter: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Shared procedural meshes
var _sphere_mesh: SphereMesh
var _torus_mesh: TorusMesh
var _box_mesh: BoxMesh
var _cyl_mesh: CylinderMesh
var _cone_mesh: CylinderMesh


func _ready() -> void:
	_rng.randomize()
	_init_shared_meshes()


func _init_shared_meshes() -> void:
	_sphere_mesh = SphereMesh.new()
	_sphere_mesh.radius = 1.0
	_sphere_mesh.height = 2.0
	_sphere_mesh.radial_segments = 18
	_sphere_mesh.rings = 12

	_torus_mesh = TorusMesh.new()
	_torus_mesh.inner_radius = 0.78
	_torus_mesh.outer_radius = 1.0
	_torus_mesh.rings = 28
	_torus_mesh.ring_segments = 10

	_box_mesh = BoxMesh.new()
	_box_mesh.size = Vector3.ONE

	_cyl_mesh = CylinderMesh.new()
	_cyl_mesh.top_radius = 1.0
	_cyl_mesh.bottom_radius = 1.0
	_cyl_mesh.height = 1.0
	_cyl_mesh.radial_segments = 14

	_cone_mesh = CylinderMesh.new()
	_cone_mesh.top_radius = 0.12
	_cone_mesh.bottom_radius = 1.0
	_cone_mesh.height = 1.0
	_cone_mesh.radial_segments = 12


func setup(anchor_center: Vector3) -> void:
	_anchor_center = anchor_center
	if _sphere_mesh == null:
		_init_shared_meshes()
	reset_arena()


func reset_arena() -> void:
	_clear_targets()
	_wave = 1
	_wave_delay_timer = 0.0
	_id_counter = 0
	_spawn_wave(_wave)


func _clear_targets() -> void:
	for t: TargetEntity in _targets:
		if is_instance_valid(t.root):
			t.root.queue_free()
	_targets.clear()


func _spawn_wave(wave_num: int) -> void:
	_clear_targets()

	var c: Vector3 = _anchor_center
	if wave_num == 1:
		# Immediate bullseye drones right ahead of launch corridor so player can open fire immediately
		_spawn_target(GameConfig.TargetKind.DRONE, c + Vector3(0.0, 2.0, -135.0), 0.0)
		_spawn_target(GameConfig.TargetKind.DRONE, c + Vector3(-42.0, 12.0, -175.0), 1.4)
		_spawn_target(GameConfig.TargetKind.DRONE, c + Vector3(44.0, -10.0, -190.0), 2.8)

		# Mid-range armored target gates
		_spawn_target(GameConfig.TargetKind.RING, c + Vector3(-58.0, 22.0, -255.0), 0.5)
		_spawn_target(GameConfig.TargetKind.RING, c + Vector3(64.0, -16.0, -285.0), 2.1)

		# Patrolling Rebel-style fighter dummies sweeping across the Star Destroyer backdrop
		_spawn_target(GameConfig.TargetKind.FIGHTER, c + Vector3(-85.0, 18.0, -320.0), 0.2)
		_spawn_target(GameConfig.TargetKind.FIGHTER, c + Vector3(92.0, 28.0, -390.0), 3.3)

		# Heavy Orbital Defense Turret
		_spawn_target(GameConfig.TargetKind.TURRET, c + Vector3(-20.0, -26.0, -355.0), 1.0)
	else:
		var drone_count: int = mini(2 + wave_num, 5)
		var ring_count: int = mini(2 + int(wave_num / 2.0), 4)
		var fighter_count: int = mini(2 + wave_num, 5)
		var turret_count: int = mini(1 + int(wave_num / 2.0), 3)

		for i: int in range(drone_count):
			var p: Vector3 = c + Vector3(
				_rng.randf_range(-95.0, 95.0),
				_rng.randf_range(-34.0, 38.0),
				_rng.randf_range(-240.0, -125.0)
			)
			_spawn_target(GameConfig.TargetKind.DRONE, p, _rng.randf_range(0.0, TAU))

		for i: int in range(ring_count):
			var p: Vector3 = c + Vector3(
				_rng.randf_range(-135.0, 135.0),
				_rng.randf_range(-42.0, 48.0),
				_rng.randf_range(-360.0, -220.0)
			)
			_spawn_target(GameConfig.TargetKind.RING, p, _rng.randf_range(0.0, TAU))

		for i: int in range(fighter_count):
			var p: Vector3 = c + Vector3(
				_rng.randf_range(-190.0, 150.0),
				_rng.randf_range(-55.0, 65.0),
				_rng.randf_range(-510.0, -250.0)
			)
			_spawn_target(GameConfig.TargetKind.FIGHTER, p, _rng.randf_range(0.0, TAU))

		for i: int in range(turret_count):
			var p: Vector3 = c + Vector3(
				_rng.randf_range(-150.0, 120.0),
				_rng.randf_range(-50.0, 35.0),
				_rng.randf_range(-470.0, -310.0)
			)
			_spawn_target(GameConfig.TargetKind.TURRET, p, _rng.randf_range(0.0, TAU))

	_total_wave_count = _targets.size()


func _spawn_target(kind: int, pos: Vector3, phase: float) -> void:
	_id_counter += 1
	var ent: TargetEntity = TargetEntity.new()
	ent.kind = kind
	ent.home_pos = pos
	ent.world_pos = pos
	ent.prev_pos = pos
	ent.phase = phase

	var root: Node3D = Node3D.new()
	root.position = pos
	add_child(root)
	ent.root = root

	var wave_hp_mult: float = 1.0 + float(_wave - 1) * 0.12

	match kind:
		GameConfig.TargetKind.DRONE:
			ent.id = "DRN-%02d" % _id_counter
			ent.display_name = "IMPERIAL TARGET DRONE %02d" % _id_counter
			ent.max_hp = 60.0 * wave_hp_mult
			ent.hp = ent.max_hp
			ent.max_shields = 0.0
			ent.shields = 0.0
			ent.base_points = 100
			ent.hit_radius = 4.6
			ent.orbit_radius_x = 4.5
			ent.orbit_radius_y = 3.2
			ent.orbit_speed = 0.9
			_build_drone_visual(ent)

		GameConfig.TargetKind.RING:
			ent.id = "RNG-%02d" % _id_counter
			ent.display_name = "ARMORED TARGET RING %02d" % _id_counter
			ent.max_hp = 90.0 * wave_hp_mult
			ent.hp = ent.max_hp
			ent.max_shields = 40.0 * wave_hp_mult
			ent.shields = ent.max_shields
			ent.base_points = 150
			ent.hit_radius = 6.5
			ent.orbit_radius_x = 12.0
			ent.orbit_radius_y = 6.0
			ent.orbit_speed = 0.45
			_build_ring_visual(ent)

		GameConfig.TargetKind.FIGHTER:
			ent.id = "RBL-%02d" % _id_counter
			ent.display_name = "REBEL FIGHTER DRONE %02d" % _id_counter
			ent.max_hp = 100.0 * wave_hp_mult
			ent.hp = ent.max_hp
			ent.max_shields = 60.0 * wave_hp_mult
			ent.shields = ent.max_shields
			ent.base_points = 250
			ent.hit_radius = 6.0
			ent.orbit_radius_x = _rng.randf_range(75.0, 120.0)
			ent.orbit_radius_y = _rng.randf_range(16.0, 34.0)
			ent.orbit_radius_z = _rng.randf_range(55.0, 95.0)
			ent.orbit_speed = _rng.randf_range(0.36, 0.50)
			_build_fighter_visual(ent)

		GameConfig.TargetKind.TURRET:
			ent.id = "TRT-%02d" % _id_counter
			ent.display_name = "ORBITAL DEFENSE TURRET %02d" % _id_counter
			ent.max_hp = 220.0 * wave_hp_mult
			ent.hp = ent.max_hp
			ent.max_shields = 100.0 * wave_hp_mult
			ent.shields = ent.max_shields
			ent.base_points = 400
			ent.hit_radius = 8.8
			ent.orbit_radius_y = 2.5
			ent.orbit_speed = 0.35
			_build_turret_visual(ent)

	_targets.append(ent)


func _make_hull_mat(ent: TargetEntity, col: Color, roughness: float = 0.48, metallic: float = 0.45) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = roughness
	mat.metallic = metallic
	ent.hull_mats.append(mat)
	ent.hull_base_colors.append(col)
	return mat


func _make_emissive_mat(col: Color, energy: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	return mat


func _attach_shield_bubble(ent: TargetEntity, radius: float) -> void:
	var s_mat: StandardMaterial3D = StandardMaterial3D.new()
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	s_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	s_mat.albedo_color = Color(0.18, 0.78, 1.0, 0.10)
	s_mat.emission_enabled = true
	s_mat.emission = Color(0.18, 0.82, 1.0)
	s_mat.emission_energy_multiplier = 1.6

	var s_mi: MeshInstance3D = MeshInstance3D.new()
	s_mi.mesh = _sphere_mesh
	s_mi.material_override = s_mat
	s_mi.scale = Vector3.ONE * radius
	s_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	ent.root.add_child(s_mi)

	ent.shield_mesh = s_mi
	ent.shield_mat = s_mat


func _build_drone_visual(ent: TargetEntity) -> void:
	var armor_mat: StandardMaterial3D = _make_hull_mat(ent, Color(0.24, 0.27, 0.31), 0.45, 0.55)
	var outer_ring_mat: StandardMaterial3D = _make_emissive_mat(Color(1.0, 0.36, 0.08), 3.4)
	var inner_ring_mat: StandardMaterial3D = _make_emissive_mat(Color(1.0, 0.72, 0.16), 4.2)

	var body: MeshInstance3D = MeshInstance3D.new()
	body.mesh = _sphere_mesh
	body.material_override = armor_mat
	body.scale = Vector3.ONE * 2.8
	ent.root.add_child(body)

	# Concentric glowing orange/red bullseye rings
	var ring_outer: MeshInstance3D = MeshInstance3D.new()
	ring_outer.mesh = _torus_mesh
	ring_outer.material_override = outer_ring_mat
	ring_outer.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	ring_outer.scale = Vector3(4.1, 4.1, 1.6)
	ring_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ent.root.add_child(ring_outer)

	var ring_inner: MeshInstance3D = MeshInstance3D.new()
	ring_inner.mesh = _torus_mesh
	ring_inner.material_override = inner_ring_mat
	ring_inner.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	ring_inner.position = Vector3(0.0, 0.0, 2.35)
	ring_inner.scale = Vector3(2.1, 2.1, 1.0)
	ring_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ent.root.add_child(ring_inner)

	# Glowing holo bullseye center
	var core: MeshInstance3D = MeshInstance3D.new()
	core.mesh = _sphere_mesh
	core.material_override = _make_emissive_mat(Color(1.0, 0.22, 0.08), 5.0)
	core.position = Vector3(0.0, 0.0, 2.4)
	core.scale = Vector3.ONE * 0.9
	ent.root.add_child(core)

	# 3 angular Imperial stabilizer fins
	for f: int in range(3):
		var fin: MeshInstance3D = MeshInstance3D.new()
		fin.mesh = _box_mesh
		fin.material_override = armor_mat
		var angle: float = float(f) * TAU / 3.0
		fin.position = Vector3(cos(angle) * 3.1, sin(angle) * 3.1, -0.4)
		fin.rotation = Vector3(0.0, 0.0, angle)
		fin.scale = Vector3(2.4, 0.45, 1.5)
		ent.root.add_child(fin)

	ent.anim_node = ring_outer


func _build_ring_visual(ent: TargetEntity) -> void:
	var armor_mat: StandardMaterial3D = _make_hull_mat(ent, Color(0.28, 0.30, 0.34), 0.46, 0.58)
	var glow_mat: StandardMaterial3D = _make_emissive_mat(Color(1.0, 0.52, 0.12), 3.6)
	var core_mat: StandardMaterial3D = _make_emissive_mat(Color(1.0, 0.78, 0.22), 5.2)

	var spinner: Node3D = Node3D.new()
	ent.root.add_child(spinner)
	ent.anim_node = spinner

	var main_ring: MeshInstance3D = MeshInstance3D.new()
	main_ring.mesh = _torus_mesh
	main_ring.material_override = armor_mat
	main_ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	main_ring.scale = Vector3(7.2, 7.2, 3.6)
	spinner.add_child(main_ring)

	var holo_ring: MeshInstance3D = MeshInstance3D.new()
	holo_ring.mesh = _torus_mesh
	holo_ring.material_override = glow_mat
	holo_ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	holo_ring.scale = Vector3(5.6, 5.6, 1.8)
	holo_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spinner.add_child(holo_ring)

	# 4 armored clamp struts
	for i: int in range(4):
		var a: float = float(i) * (PI * 0.5)
		var clamp_box: MeshInstance3D = MeshInstance3D.new()
		clamp_box.mesh = _box_mesh
		clamp_box.material_override = armor_mat
		clamp_box.position = Vector3(cos(a) * 6.8, sin(a) * 6.8, 0.0)
		clamp_box.rotation = Vector3(0.0, 0.0, a)
		clamp_box.scale = Vector3(3.2, 1.4, 2.4)
		spinner.add_child(clamp_box)

	# Central breakable generator core
	var gen_core: MeshInstance3D = MeshInstance3D.new()
	gen_core.mesh = _sphere_mesh
	gen_core.material_override = core_mat
	gen_core.scale = Vector3.ONE * 2.4
	ent.root.add_child(gen_core)

	_attach_shield_bubble(ent, 7.4)


func _build_fighter_visual(ent: TargetEntity) -> void:
	var hull_mat: StandardMaterial3D = _make_hull_mat(ent, Color(0.76, 0.77, 0.79), 0.44, 0.28)
	var trim_mat: StandardMaterial3D = _make_hull_mat(ent, Color(0.72, 0.14, 0.12), 0.42, 0.25)
	var canopy_mat: StandardMaterial3D = _make_hull_mat(ent, Color(0.08, 0.11, 0.16), 0.15, 0.80)
	var engine_mat: StandardMaterial3D = _make_emissive_mat(Color(1.0, 0.36, 0.48), 5.0)
	var alert_mat: StandardMaterial3D = _make_emissive_mat(Color(1.0, 0.72, 0.15), 3.6)
	ent.alert_mat = alert_mat

	# Sleek Rebel starfighter fuselage (-Z is nose forward)
	var fuselage: MeshInstance3D = MeshInstance3D.new()
	fuselage.mesh = _box_mesh
	fuselage.material_override = hull_mat
	fuselage.scale = Vector3(1.5, 1.25, 8.6)
	ent.root.add_child(fuselage)

	var nose: MeshInstance3D = MeshInstance3D.new()
	nose.mesh = _cone_mesh
	nose.material_override = hull_mat
	nose.position = Vector3(0.0, -0.05, -6.2)
	nose.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	nose.scale = Vector3(0.78, 4.2, 0.62)
	ent.root.add_child(nose)

	var red_stripe: MeshInstance3D = MeshInstance3D.new()
	red_stripe.mesh = _box_mesh
	red_stripe.material_override = trim_mat
	red_stripe.position = Vector3(0.0, 0.65, -2.0)
	red_stripe.scale = Vector3(0.75, 0.15, 4.5)
	ent.root.add_child(red_stripe)

	var canopy: MeshInstance3D = MeshInstance3D.new()
	canopy.mesh = _box_mesh
	canopy.material_override = canopy_mat
	canopy.position = Vector3(0.0, 0.75, 0.6)
	canopy.scale = Vector3(1.05, 0.65, 2.8)
	ent.root.add_child(canopy)

	# 4 iconic angled X-config S-foil wings + wingtip laser cannons + 4 rear ion engines
	var sfoil_angles: Array[float] = [18.0, -18.0, 162.0, -162.0]
	var engine_offsets: Array[Vector3] = [
		Vector3(1.45, 0.75, 3.6),
		Vector3(1.45, -0.75, 3.6),
		Vector3(-1.45, 0.75, 3.6),
		Vector3(-1.45, -0.75, 3.6),
	]

	for i: int in range(4):
		var wing_pivot: Node3D = Node3D.new()
		wing_pivot.rotation_degrees = Vector3(0.0, 0.0, sfoil_angles[i])
		ent.root.add_child(wing_pivot)

		var wing: MeshInstance3D = MeshInstance3D.new()
		wing.mesh = _box_mesh
		wing.material_override = hull_mat
		wing.position = Vector3(3.4, 0.0, 1.5)
		wing.scale = Vector3(5.6, 0.24, 2.5)
		wing_pivot.add_child(wing)

		var tip_cannon: MeshInstance3D = MeshInstance3D.new()
		tip_cannon.mesh = _cyl_mesh
		tip_cannon.material_override = trim_mat
		tip_cannon.position = Vector3(6.2, 0.0, -0.8)
		tip_cannon.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		tip_cannon.scale = Vector3(0.18, 4.6, 0.18)
		wing_pivot.add_child(tip_cannon)

		var eng_housing: MeshInstance3D = MeshInstance3D.new()
		eng_housing.mesh = _cyl_mesh
		eng_housing.material_override = hull_mat
		eng_housing.position = engine_offsets[i]
		eng_housing.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		eng_housing.scale = Vector3(0.52, 2.6, 0.52)
		ent.root.add_child(eng_housing)

		var eng_glow: MeshInstance3D = MeshInstance3D.new()
		eng_glow.mesh = _sphere_mesh
		eng_glow.material_override = engine_mat
		eng_glow.position = engine_offsets[i] + Vector3(0.0, 0.0, 1.35)
		eng_glow.scale = Vector3(0.45, 0.45, 0.65)
		eng_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ent.root.add_child(eng_glow)

	# Sensor alert beacon above fuselage (amber when calm/unaware, red when alerted!)
	var alert_beacon: MeshInstance3D = MeshInstance3D.new()
	alert_beacon.mesh = _sphere_mesh
	alert_beacon.material_override = alert_mat
	alert_beacon.position = Vector3(0.0, 1.85, 0.8)
	alert_beacon.scale = Vector3.ONE * 0.52
	alert_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ent.root.add_child(alert_beacon)

	_attach_shield_bubble(ent, 6.8)


func _build_turret_visual(ent: TargetEntity) -> void:
	var hull_mat: StandardMaterial3D = _make_hull_mat(ent, Color(0.24, 0.26, 0.30), 0.52, 0.52)
	var dark_mat: StandardMaterial3D = _make_hull_mat(ent, Color(0.14, 0.16, 0.19), 0.58, 0.60)
	var reactor_mat: StandardMaterial3D = _make_emissive_mat(Color(1.0, 0.56, 0.10), 4.8)
	var alert_mat: StandardMaterial3D = _make_emissive_mat(Color(1.0, 0.68, 0.15), 3.4)
	ent.alert_mat = alert_mat

	# Heavy octagonal platform base
	var base: MeshInstance3D = MeshInstance3D.new()
	base.mesh = _cyl_mesh
	base.material_override = hull_mat
	base.scale = Vector3(7.4, 3.4, 7.4)
	ent.root.add_child(base)

	# 4 heavy side armor sponsons
	for i: int in range(4):
		var a: float = float(i) * (PI * 0.5)
		var sponson: MeshInstance3D = MeshInstance3D.new()
		sponson.mesh = _box_mesh
		sponson.material_override = dark_mat
		sponson.position = Vector3(cos(a) * 7.8, -0.4, sin(a) * 7.8)
		sponson.rotation = Vector3(0.0, -a, 0.0)
		sponson.scale = Vector3(3.4, 3.0, 4.2)
		ent.root.add_child(sponson)

	# Glowing amber reactor core underneath
	var reactor: MeshInstance3D = MeshInstance3D.new()
	reactor.mesh = _sphere_mesh
	reactor.material_override = reactor_mat
	reactor.position = Vector3(0.0, -2.8, 0.0)
	reactor.scale = Vector3(2.8, 2.2, 2.8)
	reactor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ent.root.add_child(reactor)

	# Rotating dual-gun dome on top
	var dome_pivot: Node3D = Node3D.new()
	dome_pivot.position = Vector3(0.0, 2.2, 0.0)
	ent.root.add_child(dome_pivot)
	ent.anim_node = dome_pivot

	var dome: MeshInstance3D = MeshInstance3D.new()
	dome.mesh = _sphere_mesh
	dome.material_override = hull_mat
	dome.scale = Vector3(4.2, 2.8, 4.2)
	dome_pivot.add_child(dome)

	for side: float in [-1.15, 1.15]:
		var barrel: MeshInstance3D = MeshInstance3D.new()
		barrel.mesh = _cyl_mesh
		barrel.material_override = dark_mat
		barrel.position = Vector3(side, 0.6, -4.6)
		barrel.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		barrel.scale = Vector3(0.42, 7.2, 0.42)
		dome_pivot.add_child(barrel)

	var sensor_eye: MeshInstance3D = MeshInstance3D.new()
	sensor_eye.mesh = _sphere_mesh
	sensor_eye.material_override = alert_mat
	sensor_eye.position = Vector3(0.0, 2.9, -1.2)
	sensor_eye.scale = Vector3.ONE * 0.72
	sensor_eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome_pivot.add_child(sensor_eye)

	_attach_shield_bubble(ent, 9.6)


func update_targets(delta: float, player_pos: Vector3, player_cloaked: bool) -> void:
	var active_count: int = 0
	for ent: TargetEntity in _targets:
		if not ent.alive:
			continue
		active_count += 1
		ent.prev_pos = ent.world_pos

		var dist_to_player: float = ent.world_pos.distance_to(player_pos)
		var is_alert: bool = (not player_cloaked) and (dist_to_player <= ALERT_DISTANCE)
		ent.alerted = is_alert

		match ent.kind:
			GameConfig.TargetKind.DRONE:
				ent.phase += delta * ent.orbit_speed
				ent.world_pos = ent.home_pos + Vector3(
					sin(ent.phase * 0.7) * ent.orbit_radius_x,
					cos(ent.phase) * ent.orbit_radius_y,
					0.0
				)
				if ent.anim_node != null:
					ent.anim_node.rotate_z(delta * 1.4)
				var to_player_d: Vector3 = player_pos - ent.world_pos
				if to_player_d.length_squared() > 4.0:
					var away_dir: Vector3 = (-to_player_d).normalized()
					var up_d: Vector3 = Vector3.UP if absf(away_dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
					ent.root.basis = ent.root.basis.slerp(Basis.looking_at(away_dir, up_d), minf(delta * 2.5, 1.0))

			GameConfig.TargetKind.RING:
				ent.phase += delta * ent.orbit_speed
				ent.world_pos = ent.home_pos + Vector3(
					sin(ent.phase) * ent.orbit_radius_x,
					cos(ent.phase * 1.3) * ent.orbit_radius_y,
					sin(ent.phase * 0.6) * 8.0
				)
				if ent.anim_node != null:
					ent.anim_node.rotate_z(delta * 1.25)

			GameConfig.TargetKind.FIGHTER:
				var speed_mult: float = 1.42 if is_alert else 0.85
				ent.phase += delta * ent.orbit_speed * speed_mult
				# Smooth figure-8 patrol path; adds evasive weaving when alerted to uncloaked player
				var weave: Vector3 = Vector3.ZERO
				if is_alert:
					weave = Vector3(
						sin(ent.phase * 4.3) * 14.0,
						cos(ent.phase * 3.7) * 9.5,
						sin(ent.phase * 2.9) * 8.0
					)
				ent.world_pos = ent.home_pos + Vector3(
					sin(ent.phase) * ent.orbit_radius_x,
					sin(ent.phase * 1.5) * ent.orbit_radius_y,
					sin(ent.phase * 2.0) * ent.orbit_radius_z
				) + weave

			GameConfig.TargetKind.TURRET:
				ent.phase += delta * ent.orbit_speed
				ent.world_pos = ent.home_pos + Vector3(0.0, sin(ent.phase) * ent.orbit_radius_y, 0.0)
				if ent.anim_node != null:
					if is_alert:
						var to_p: Vector3 = player_pos - ent.world_pos
						to_p.y = 0.0
						if to_p.length_squared() > 1.0:
							var target_yaw: float = atan2(-to_p.x, -to_p.z)
							ent.anim_node.rotation.y = lerp_angle(ent.anim_node.rotation.y, target_yaw, minf(delta * 2.4, 1.0))
					else:
						ent.anim_node.rotate_y(delta * 0.45)

		if delta > 0.0001:
			ent.velocity = (ent.world_pos - ent.prev_pos) / delta
		ent.root.global_position = ent.world_pos

		# Orient Rebel fighter smoothly along velocity with authentic combat banking
		if ent.kind == GameConfig.TargetKind.FIGHTER and ent.velocity.length_squared() > 4.0:
			var fwd: Vector3 = ent.velocity.normalized()
			var up_ref: Vector3 = Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
			var desired_basis: Basis = Basis.looking_at(fwd, up_ref)
			var bank_angle: float = clampf(-cos(ent.phase) * (0.68 if is_alert else 0.35), -0.9, 0.9)
			desired_basis = desired_basis.rotated(fwd, bank_angle)
			ent.root.basis = ent.root.basis.slerp(desired_basis, minf(delta * 5.0, 1.0))

		# Update sensor lock beacon color (red = alerted, amber = unaware / player cloaked)
		if ent.alert_mat != null:
			var col: Color = Color(1.0, 0.12, 0.10) if is_alert else Color(1.0, 0.72, 0.16)
			ent.alert_mat.albedo_color = col
			ent.alert_mat.emission = col
			ent.alert_mat.emission_energy_multiplier = 5.4 if is_alert else 2.6

		# Update hull damage hit flash
		if ent.hit_flash_timer > 0.0:
			ent.hit_flash_timer = maxf(0.0, ent.hit_flash_timer - delta)
			var f: float = ent.hit_flash_timer / 0.18
			for m_idx: int in range(ent.hull_mats.size()):
				var mat: StandardMaterial3D = ent.hull_mats[m_idx]
				mat.emission_enabled = f > 0.01
				mat.emission = Color(1.0, 0.65, 0.25)
				mat.emission_energy_multiplier = 3.8 * f
		else:
			for mat: StandardMaterial3D in ent.hull_mats:
				if mat.emission_enabled:
					mat.emission_enabled = false

		# Update translucent cyan deflector shield bubble & hit flash
		if ent.shield_mesh != null and ent.shield_mat != null:
			if ent.shield_flash_timer > 0.0:
				ent.shield_flash_timer = maxf(0.0, ent.shield_flash_timer - delta)
			var has_shields: bool = ent.shields > 0.0
			ent.shield_mesh.visible = has_shields or ent.shield_flash_timer > 0.0
			if ent.shield_mesh.visible:
				var sf: float = clampf(ent.shield_flash_timer / 0.38, 0.0, 1.0)
				var base_alpha: float = 0.09 if has_shields else 0.0
				ent.shield_mat.albedo_color.a = base_alpha + 0.52 * sf
				ent.shield_mat.emission_energy_multiplier = 1.6 + 5.2 * sf

	# Automatic wave progression when all targets in the current wave are destroyed
	if active_count == 0 and _total_wave_count > 0:
		_wave_delay_timer += delta
		if _wave_delay_timer >= WAVE_BREATHER_TIME:
			_wave_delay_timer = 0.0
			_wave += 1
			_spawn_wave(_wave)


func check_segment_hit(from_pos: Vector3, to_pos: Vector3, damage: float, is_ambush: bool) -> Dictionary:
	var seg: Vector3 = to_pos - from_pos
	var seg_len_sq: float = seg.length_squared()

	var best_t: float = 2.0
	var best_ent: TargetEntity = null
	var best_hit_pos: Vector3 = to_pos

	for ent: TargetEntity in _targets:
		if not ent.alive:
			continue

		var t: float = 0.0
		if seg_len_sq > 0.00001:
			t = clampf((ent.world_pos - from_pos).dot(seg) / seg_len_sq, 0.0, 1.0)
		var closest: Vector3 = from_pos + seg * t
		var dist_sq: float = closest.distance_squared_to(ent.world_pos)
		var r_sq: float = ent.hit_radius * ent.hit_radius
		if dist_sq <= r_sq and t < best_t:
			best_t = t
			best_ent = ent
			best_hit_pos = closest

	if best_ent == null:
		return {"hit": false}

	var applied_damage: float = damage * (AMBUSH_DAMAGE_MULT if is_ambush else 1.0)
	var shield_hit: bool = false

	if best_ent.shields > 0.0:
		shield_hit = true
		best_ent.shield_flash_timer = 0.38
		var remaining: float = applied_damage - best_ent.shields
		best_ent.shields = maxf(0.0, best_ent.shields - applied_damage)
		if remaining > 0.0:
			best_ent.hp = maxf(0.0, best_ent.hp - remaining)
			best_ent.hit_flash_timer = 0.18
	else:
		best_ent.hp = maxf(0.0, best_ent.hp - applied_damage)
		best_ent.hit_flash_timer = 0.18

	var destroyed: bool = best_ent.hp <= 0.0
	var ambush_bonus: bool = false
	var points: int = 0

	if destroyed:
		best_ent.alive = false
		ambush_bonus = is_ambush
		points = best_ent.base_points + (AMBUSH_BONUS_POINTS if ambush_bonus else 0)
		if is_instance_valid(best_ent.root):
			best_ent.root.queue_free()

	return {
		"hit": true,
		"target_id": best_ent.id,
		"target_name": best_ent.display_name,
		"position": best_hit_pos,
		"damage": applied_damage,
		"shield_hit": shield_hit,
		"destroyed": destroyed,
		"ambush_bonus": ambush_bonus,
		"points": points,
	}


func get_targets_snapshot(camera: Camera3D, ship_transform: Transform3D, bolt_speed: float) -> Array[Dictionary]:
	var snapshot: Array[Dictionary] = []
	var inv_ship: Transform3D = ship_transform.affine_inverse()
	var ship_pos: Vector3 = ship_transform.origin
	var safe_bolt_speed: float = maxf(bolt_speed, 1.0)

	for ent: TargetEntity in _targets:
		if not ent.alive:
			continue

		var rel_pos: Vector3 = inv_ship * ent.world_pos
		var distance: float = ship_pos.distance_to(ent.world_pos)

		var in_front: bool = false
		var screen_pos: Vector2 = Vector2.ZERO
		var lead_in_front: bool = false
		var lead_screen_pos: Vector2 = Vector2.ZERO

		var lead_pos: Vector3 = _compute_lead_point(ship_pos, ent.world_pos, ent.velocity, safe_bolt_speed)

		if camera != null:
			in_front = not camera.is_position_behind(ent.world_pos)
			screen_pos = camera.unproject_position(ent.world_pos)
			lead_in_front = not camera.is_position_behind(lead_pos)
			lead_screen_pos = camera.unproject_position(lead_pos)

		snapshot.append({
			"id": ent.id,
			"name": ent.display_name,
			"kind": ent.kind,
			"world_pos": ent.world_pos,
			"velocity": ent.velocity,
			"rel_pos": rel_pos,
			"distance": distance,
			"hp": ent.hp,
			"max_hp": ent.max_hp,
			"shields": ent.shields,
			"max_shields": ent.max_shields,
			"alerted": ent.alerted,
			"in_front": in_front,
			"screen_pos": screen_pos,
			"lead_screen_pos": lead_screen_pos,
			"lead_in_front": lead_in_front,
		})

	snapshot.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["distance"]) < float(b["distance"])
	)
	return snapshot


func _compute_lead_point(shooter_pos: Vector3, target_pos: Vector3, target_vel: Vector3, projectile_speed: float) -> Vector3:
	var r: Vector3 = target_pos - shooter_pos
	var a: float = target_vel.dot(target_vel) - projectile_speed * projectile_speed
	var b: float = 2.0 * r.dot(target_vel)
	var c: float = r.dot(r)

	var t: float = r.length() / projectile_speed
	if absf(a) < 0.001:
		if absf(b) > 0.001:
			var t_lin: float = -c / b
			if t_lin > 0.0:
				t = t_lin
	else:
		var disc: float = b * b - 4.0 * a * c
		if disc >= 0.0:
			var sqrt_d: float = sqrt(disc)
			var t1: float = (-b - sqrt_d) / (2.0 * a)
			var t2: float = (-b + sqrt_d) / (2.0 * a)
			if t1 > 0.0 and t2 > 0.0:
				t = minf(t1, t2)
			elif t1 > 0.0:
				t = t1
			elif t2 > 0.0:
				t = t2

	t = clampf(t, 0.0, 2.5)
	return target_pos + target_vel * t


func get_wave() -> int:
	return _wave


func get_active_count() -> int:
	var count: int = 0
	for ent: TargetEntity in _targets:
		if ent.alive:
			count += 1
	return count


func get_total_wave_count() -> int:
	return _total_wave_count
