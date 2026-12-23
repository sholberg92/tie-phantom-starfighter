class_name TiePhantomShip
extends Node3D

const CLOAK_HULL_SHADER_PATH := "res://shaders/cloak_hull.gdshader"
const CLOAK_GLASS_SHADER_PATH := "res://shaders/cloak_glass.gdshader"
const ION_THRUSTER_SHADER_PATH := "res://shaders/ion_thruster.gdshader"
const CLOAK_SWAP_THRESHOLD := 0.005

const GEAR_TRANSITION_SPEED := 0.58
const ELEVATOR_PLATFORM_THICKNESS := 0.05

var _model_root: Node3D = null
var _muzzle_markers: Array[Marker3D] = []

var _hull_surfaces: Array[Dictionary] = []
var _glass_materials: Array[ShaderMaterial] = []
var _engine_plumes: Array[Dictionary] = []
var _wingtip_strobes: Array[Dictionary] = []

var _aft_engine_light: OmniLight3D = null
var _fire_flash_light: OmniLight3D = null
var _landing_lights: Array[SpotLight3D] = []
var _hatch_shaft_light: OmniLight3D = null

var _cloak_hull_shader: Shader = null
var _cloak_glass_shader: Shader = null
var _ion_thruster_shader: Shader = null

var _camera_mode: int = GameConfig.CameraMode.CHASE
var _cockpit_view: float = 0.0
var _cloak_time: float = 0.0
var _using_cloak_materials: bool = false

var _smoothed_throttle: float = 0.25
var _smoothed_boost: float = 0.0

# Retractable Imperial landing gear state
var _gear_root: Node3D = null
var _gear_struts: Array[Dictionary] = []
var _gear_amount: float = 0.0

# Ventral elevator exit hatch state
var _hatch_root: Node3D = null
var _hatch_left_door_hinge: Node3D = null
var _hatch_right_door_hinge: Node3D = null
var _hatch_column_outer: MeshInstance3D = null
var _hatch_column_inner: MeshInstance3D = null
var _elevator_platform_node: Node3D = null
var _elevator_rim_materials: Array[StandardMaterial3D] = []
var _hatch_amount: float = 0.0

# Landed collision bodies (hull + moving elevator platform)
var _landed_hull_body: StaticBody3D = null
var _elevator_platform_body: StaticBody3D = null
var _landed_collision_shapes: Array[CollisionShape3D] = []
var _landed_collision_enabled: bool = false


func _ready() -> void:
	_cloak_hull_shader = load(CLOAK_HULL_SHADER_PATH) as Shader
	_cloak_glass_shader = load(CLOAK_GLASS_SHADER_PATH) as Shader
	_ion_thruster_shader = load(ION_THRUSTER_SHADER_PATH) as Shader

	_build_model()
	_build_muzzle_markers()
	_build_wingtip_details()
	_build_engine_plumes()
	_build_landing_gear()
	_build_elevator_hatch()
	_build_landed_hull_collision()
	_build_fire_flash_light()

	# Apply any state configured prior to _ready().
	set_camera_mode(_camera_mode)
	_apply_landing_gear_pose()
	_apply_elevator_hatch_pose()
	_apply_landed_collision()


func get_model_root() -> Node3D:
	return _model_root


func get_muzzle_global_transform(index: int) -> Transform3D:
	var count := GameConfig.CANNON_MUZZLES.size()
	if count == 0:
		return global_transform
	var safe_idx := posmod(index, count)
	if safe_idx < _muzzle_markers.size() and is_inside_tree():
		return _muzzle_markers[safe_idx].global_transform
	return global_transform * Transform3D(Basis.IDENTITY, GameConfig.CANNON_MUZZLES[safe_idx])


func set_camera_mode(mode: int) -> void:
	_camera_mode = mode
	_cockpit_view = 1.0 if mode == GameConfig.CameraMode.COCKPIT else 0.0

	for glass_mat in _glass_materials:
		glass_mat.set_shader_parameter("cockpit_mode", _cockpit_view)

	for entry in _hull_surfaces:
		var cloak_mat := entry["cloak_mat"] as ShaderMaterial
		if cloak_mat != null:
			cloak_mat.set_shader_parameter("cockpit_view", _cockpit_view)
		# Hide the GLB's chunky built-in placeholder Interior meshes in 1st-person so
		# our bespoke live-animated CockpitInterior sits cleanly behind the real GLB glass panes.
		if entry["is_interior"]:
			var mesh_inst := entry["mesh"] as MeshInstance3D
			if mesh_inst != null:
				mesh_inst.visible = (mode != GameConfig.CameraMode.COCKPIT)


func set_landing_gear(deployed: bool, delta: float) -> void:
	var target := 1.0 if deployed else 0.0
	var step := maxf(delta, 0.0) * GEAR_TRANSITION_SPEED
	if step > 0.0:
		_gear_amount = move_toward(_gear_amount, target, step)
	else:
		_gear_amount = clampf(_gear_amount, 0.0, 1.0)
	_apply_landing_gear_pose()


func get_gear_amount() -> float:
	return _gear_amount


func set_elevator_hatch(open_amount: float) -> void:
	_hatch_amount = clampf(open_amount, 0.0, 1.0)
	_apply_elevator_hatch_pose()


func get_hatch_amount() -> float:
	return _hatch_amount


func get_elevator_platform_global_pos() -> Vector3:
	if _elevator_platform_node != null and is_inside_tree():
		return _elevator_platform_node.global_position
	var lift_t := _smoothstep(0.20, 1.0, _hatch_amount)
	var local_pos := GameConfig.SHIP_HATCH_LOCAL_TOP.lerp(GameConfig.SHIP_HATCH_LOCAL_BOTTOM, lift_t)
	return global_transform * local_pos


func set_landed_collision_enabled(enabled: bool) -> void:
	_landed_collision_enabled = enabled
	_apply_landed_collision()


func update_visuals(
	delta: float,
	cloak_amount: float,
	throttle: float,
	is_boosting: bool,
	fire_flash: float
) -> void:
	var dt := maxf(delta, 0.0)
	var clamped_cloak := clampf(cloak_amount, 0.0, 1.0)
	var clamped_throttle := clampf(throttle, 0.0, 1.0)
	var clamped_flash := clampf(fire_flash, 0.0, 1.0)

	_cloak_time = fmod(_cloak_time + dt, 10000.0)

	# Smooth throttle & afterburner response for realistic ion ramp-up and landed idle-down.
	var throttle_rate := 1.0 - exp(-dt * 9.5) if dt > 0.0 else 1.0
	var boost_rate := 1.0 - exp(-dt * 7.5) if dt > 0.0 else 1.0
	_smoothed_throttle = lerpf(_smoothed_throttle, clamped_throttle, throttle_rate)
	_smoothed_boost = lerpf(_smoothed_boost, 1.0 if is_boosting else 0.0, boost_rate)

	# Keep crisp opaque PBR materials active whenever visible (zero transparent sorting artifacts).
	var want_cloak_materials := clamped_cloak > CLOAK_SWAP_THRESHOLD
	if want_cloak_materials != _using_cloak_materials:
		_swap_hull_materials(want_cloak_materials)

	var idle_factor := _smoothstep(0.0, 0.06, _smoothed_throttle)
	var engine_drive := lerpf(0.28, 1.35, _smoothed_throttle) * lerpf(1.0, 1.52, _smoothed_boost)
	var engine_cloak_fade := pow(1.0 - clamped_cloak, 1.65)
	var ion_pulse := 1.0 + 0.055 * sin(_cloak_time * 34.0) + 0.03 * cos(_cloak_time * 53.0)

	for entry in _hull_surfaces:
		var is_engine: bool = entry["is_engine_glow"]
		var is_dynamic: bool = entry["is_dynamic"]
		if _using_cloak_materials:
			var cloak_mat := entry["cloak_mat"] as ShaderMaterial
			cloak_mat.set_shader_parameter("cloak_amount", clamped_cloak)
			cloak_mat.set_shader_parameter("cloak_time", _cloak_time)
			cloak_mat.set_shader_parameter("cockpit_view", _cockpit_view)
			if is_dynamic:
				var mesh_inst := entry["mesh"] as MeshInstance3D
				if mesh_inst != null:
					cloak_mat.set_shader_parameter(
						"mesh_to_ship",
						Projection(_get_transform_relative_to_ship(mesh_inst))
					)
			if is_engine:
				var base_energy: float = entry["base_emission_energy"]
				cloak_mat.set_shader_parameter(
					"emission_strength",
					base_energy * engine_drive * ion_pulse * engine_cloak_fade
				)
		elif is_engine:
			var opaque_mat := entry["opaque_mat"] as StandardMaterial3D
			if opaque_mat != null:
				var base_energy: float = entry["base_emission_energy"]
				opaque_mat.emission_energy_multiplier = base_energy * engine_drive * ion_pulse
				if entry["is_aperture"]:
					var ember_col := Color(0.95, 0.24, 0.05, 1.0)
					var cruise_col := Color(1.0, 0.44, 0.12, 1.0)
					var boost_col := Color(0.82, 0.90, 1.0, 1.0)
					var target_col := ember_col.lerp(cruise_col, idle_factor).lerp(boost_col, _smoothed_boost * 0.45)
					opaque_mat.emission = target_col

	for glass_mat in _glass_materials:
		glass_mat.set_shader_parameter("cockpit_mode", _cockpit_view)
		glass_mat.set_shader_parameter("cloak_amount", clamped_cloak)
		glass_mat.set_shader_parameter("cloak_time", _cloak_time)
		glass_mat.set_shader_parameter("fire_flash", clamped_flash)

	_update_engine_plumes(engine_cloak_fade)
	_update_wingtip_strobes(clamped_cloak)
	_update_auxiliary_lights(engine_cloak_fade)

	if _fire_flash_light != null:
		var flash_visibility := lerpf(1.0, 0.35, clamped_cloak)
		_fire_flash_light.light_energy = clamped_flash * 0.75 * flash_visibility
		_fire_flash_light.visible = _fire_flash_light.light_energy > 0.01


func _build_model() -> void:
	_model_root = Node3D.new()
	_model_root.name = "ModelRoot"
	# Raw GLB has nose toward +Z and engines toward -Z; rotate 180 deg around Y to align nose to Godot forward (-Z).
	_model_root.rotation.y = PI
	add_child(_model_root)

	var scene_res := load(GameConfig.TIE_MODEL_PATH) as PackedScene
	if scene_res == null:
		push_error("TiePhantomShip: Failed to load TIE Phantom GLB at %s" % GameConfig.TIE_MODEL_PATH)
		return

	var model_instance := scene_res.instantiate()
	model_instance.name = "TiePhantomGLB"
	_model_root.add_child(model_instance)

	_process_meshes_recursive(model_instance)


func _process_meshes_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		_configure_mesh_instance(node as MeshInstance3D)
	for child in node.get_children():
		_process_meshes_recursive(child)


func _configure_mesh_instance(mesh_inst: MeshInstance3D) -> void:
	var mesh := mesh_inst.mesh
	if mesh == null:
		return

	var mesh_to_ship := _get_transform_relative_to_ship(mesh_inst)
	var mesh_name := mesh_inst.name
	var is_interior := _has_ancestor_or_self_named(mesh_inst, "Interior")

	for surface_idx in range(mesh.get_surface_count()):
		var orig_mat := mesh_inst.get_active_material(surface_idx)
		if orig_mat == null:
			orig_mat = mesh.surface_get_material(surface_idx)
		var mat_name := orig_mat.resource_name if orig_mat != null else ""

		var is_window := mesh_name.contains("DarkWindow") or mat_name.contains("DarkWindow")
		var is_engine_glow := mesh_name.contains("RedEngineGlow") or mat_name.contains("RedEngineGlow")

		if is_window:
			var glass_mat := ShaderMaterial.new()
			glass_mat.shader = _cloak_glass_shader
			glass_mat.set_shader_parameter("mesh_to_ship", Projection(mesh_to_ship))
			glass_mat.set_shader_parameter("cockpit_mode", _cockpit_view)
			glass_mat.set_shader_parameter("cloak_amount", 0.0)
			glass_mat.set_shader_parameter("cloak_time", 0.0)
			glass_mat.set_shader_parameter("fire_flash", 0.0)
			mesh_inst.set_surface_override_material(surface_idx, glass_mat)
			_glass_materials.append(glass_mat)
			continue

		var opaque_mat := _build_tuned_opaque_material(orig_mat, mat_name, is_interior, is_engine_glow)
		var cloak_mat := _build_cloak_hull_material(opaque_mat, mesh_to_ship, is_interior)

		# Start with crisp opaque material active (cloak_amount == 0.0).
		mesh_inst.set_surface_override_material(surface_idx, opaque_mat)

		_hull_surfaces.append({
			"mesh": mesh_inst,
			"surface_idx": surface_idx,
			"opaque_mat": opaque_mat,
			"cloak_mat": cloak_mat,
			"is_interior": is_interior,
			"is_engine_glow": is_engine_glow,
			"is_aperture": false,
			"is_dynamic": false,
			"base_emission_energy": opaque_mat.emission_energy_multiplier if opaque_mat.emission_enabled else 0.0,
		})


func _register_procedural_hull_mesh(
	mesh_inst: MeshInstance3D,
	opaque_mat: StandardMaterial3D,
	is_engine_glow: bool = false,
	is_aperture: bool = false,
	is_dynamic: bool = false
) -> void:
	if mesh_inst == null or mesh_inst.mesh == null:
		return
	var mesh_to_ship := _get_transform_relative_to_ship(mesh_inst)
	var cloak_mat := _build_cloak_hull_material(opaque_mat, mesh_to_ship, false)
	mesh_inst.set_surface_override_material(0, cloak_mat if _using_cloak_materials else opaque_mat)
	_hull_surfaces.append({
		"mesh": mesh_inst,
		"surface_idx": 0,
		"opaque_mat": opaque_mat,
		"cloak_mat": cloak_mat,
		"is_interior": false,
		"is_engine_glow": is_engine_glow,
		"is_aperture": is_aperture,
		"is_dynamic": is_dynamic,
		"base_emission_energy": opaque_mat.emission_energy_multiplier if opaque_mat.emission_enabled else 0.0,
	})


func _build_tuned_opaque_material(
	orig_mat: Material,
	mat_name: String,
	is_interior: bool,
	is_engine_glow: bool
) -> StandardMaterial3D:
	var mat: StandardMaterial3D
	if orig_mat is StandardMaterial3D:
		mat = (orig_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
	else:
		mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.32, 0.35, 0.39, 1.0)
		mat.metallic = 0.6
		mat.roughness = 0.42

	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_BACK

	if is_engine_glow:
		mat.albedo_color = Color(0.95, 0.18, 0.05, 1.0)
		mat.metallic = 0.0
		mat.roughness = 0.35
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.26, 0.06, 1.0)
		mat.emission_energy_multiplier = 1.65
		return mat

	if is_interior:
		if mat.emission_enabled:
			if mat_name.contains("WhiteLight"):
				mat.emission_energy_multiplier = 1.15
			elif mat_name.contains("GreyLight"):
				mat.emission_energy_multiplier = 0.9
			else:
				mat.emission_energy_multiplier = 1.65
			mat.metallic = 0.0
			mat.roughness = clampf(mat.roughness, 0.4, 0.85)
		else:
			mat.metallic = clampf(mat.metallic, 0.15, 0.65)
			mat.roughness = clampf(mat.roughness, 0.28, 0.58)
			if mat_name.contains("BlackScreen"):
				mat.albedo_color = Color(0.02, 0.03, 0.04, 1.0)
				mat.roughness = 0.22
		return mat

	# Tune exterior TIE Phantom Imperial durasteel & solar wing panels for crisp Forward+ contrast.
	if mat_name == "TieWIng" or mat_name.contains("TieWing") or mat_name.contains("TieWIng"):
		mat.albedo_color = Color(0.032, 0.038, 0.052, 1.0)
		mat.metallic = 0.52
		mat.roughness = 0.24
	elif mat_name == "Metal":
		mat.albedo_color = mat.albedo_color.lerp(Color(0.34, 0.37, 0.41, 1.0), 0.35)
		mat.metallic = 0.62
		mat.roughness = 0.40
	elif mat_name == "MetalDark":
		mat.albedo_color = mat.albedo_color.lerp(Color(0.14, 0.16, 0.19, 1.0), 0.30)
		mat.metallic = 0.68
		mat.roughness = 0.38
	elif mat_name.contains("PolishedMetal"):
		mat.metallic = 0.72
		mat.roughness = 0.28
	elif mat_name == "Dark":
		mat.albedo_color = Color(0.042, 0.046, 0.054, 1.0)
		mat.metallic = 0.40
		mat.roughness = 0.46
	elif mat_name == "MetalOrange":
		mat.metallic = 0.55
		mat.roughness = 0.36
	else:
		mat.metallic = clampf(mat.metallic, 0.0, 0.75)
		mat.roughness = clampf(mat.roughness, 0.22, 0.62)

	return mat


func _build_cloak_hull_material(
	opaque_mat: StandardMaterial3D,
	mesh_to_ship: Transform3D,
	is_interior: bool
) -> ShaderMaterial:
	var cloak_mat := ShaderMaterial.new()
	cloak_mat.shader = _cloak_hull_shader
	cloak_mat.set_shader_parameter("albedo_color", opaque_mat.albedo_color)
	cloak_mat.set_shader_parameter(
		"emission_color",
		opaque_mat.emission if opaque_mat.emission_enabled else Color(0.0, 0.0, 0.0, 1.0)
	)
	cloak_mat.set_shader_parameter(
		"emission_strength",
		opaque_mat.emission_energy_multiplier if opaque_mat.emission_enabled else 0.0
	)
	cloak_mat.set_shader_parameter("metallic_val", opaque_mat.metallic)
	cloak_mat.set_shader_parameter("roughness_val", opaque_mat.roughness)
	cloak_mat.set_shader_parameter("cloak_amount", 0.0)
	cloak_mat.set_shader_parameter("cloak_time", 0.0)
	cloak_mat.set_shader_parameter("is_interior", 1.0 if is_interior else 0.0)
	cloak_mat.set_shader_parameter("cockpit_view", _cockpit_view)
	cloak_mat.set_shader_parameter("mesh_to_ship", Projection(mesh_to_ship))
	return cloak_mat


func _swap_hull_materials(use_cloak: bool) -> void:
	_using_cloak_materials = use_cloak
	for entry in _hull_surfaces:
		var mesh_inst := entry["mesh"] as MeshInstance3D
		if mesh_inst == null:
			continue
		var surface_idx: int = entry["surface_idx"]
		var target_mat: Material = entry["cloak_mat"] if use_cloak else entry["opaque_mat"]
		mesh_inst.set_surface_override_material(surface_idx, target_mat)


func _build_muzzle_markers() -> void:
	var muzzle_root := Node3D.new()
	muzzle_root.name = "CannonMuzzles"
	add_child(muzzle_root)

	for i in range(GameConfig.CANNON_MUZZLES.size()):
		var marker := Marker3D.new()
		var label := GameConfig.CANNON_LABELS[i] if i < GameConfig.CANNON_LABELS.size() else str(i)
		marker.name = "Muzzle_%d_%s" % [i, label]
		marker.position = GameConfig.CANNON_MUZZLES[i]
		muzzle_root.add_child(marker)
		_muzzle_markers.append(marker)


# ==============================================================================
# COCKPIT-VISIBLE TRI-WINGTIP HARDWARE & NAVIGATION STROBES
# ==============================================================================
func _build_wingtip_details() -> void:
	var wingtip_root := Node3D.new()
	wingtip_root.name = "WingtipHardware"
	add_child(wingtip_root)

	# 3-fold rotational symmetry matching GameConfig.CANNON_MUZZLES[0, 1, 2]:
	#   0 (Top):         angle = 0.0      -> (0.0,  2.626, -6.634)
	#   1 (Port Lower):  angle = +2*PI/3  -> (-2.274, -1.313, -6.634)
	#   2 (Stbd Lower):  angle = -2*PI/3  -> (+2.274, -1.313, -6.634)
	var boom_angles: Array[float] = [0.0, TAU / 3.0, -TAU / 3.0]
	var strobe_colors: Array[Color] = [
		Color(0.84, 0.95, 1.0, 1.0),  # Dorsal: ice-white strobe
		Color(1.0, 0.14, 0.08, 1.0),  # Port: crimson nav beacon
		Color(0.14, 1.0, 0.36, 1.0),  # Starboard: emerald nav beacon
	]
	var boom_names: Array[String] = ["Dorsal", "PortLower", "StarboardLower"]

	var light_durasteel := _make_pbr_material(Color(0.54, 0.58, 0.64, 1.0), 0.70, 0.28)
	var dark_gunmetal := _make_pbr_material(Color(0.15, 0.17, 0.20, 1.0), 0.78, 0.34)
	var accent_trim := _make_pbr_material(Color(0.68, 0.72, 0.78, 1.0), 0.76, 0.22)

	for i in range(3):
		var boom := Node3D.new()
		boom.name = "WingBoom_%s" % boom_names[i]
		boom.rotation.z = boom_angles[i]
		wingtip_root.add_child(boom)

		# 1. Forward cannon-housing armored shroud hugging the wingtip barrel (z = -5.50..-6.36).
		var shroud_mesh := CylinderMesh.new()
		shroud_mesh.top_radius = 0.072
		shroud_mesh.bottom_radius = 0.105
		shroud_mesh.height = 0.88
		shroud_mesh.radial_segments = 8
		_add_hull_mesh(
			boom,
			"CannonShroud",
			shroud_mesh,
			light_durasteel.duplicate() as StandardMaterial3D,
			Vector3(0.0, 2.626, -5.92),
			Vector3(-PI * 0.5, 0.0, 0.0),
			false,
			Vector3(1.08, 1.0, 0.96)
		)

		# Slotted forward cooling collar & muzzle tip ring right behind muzzle z = -6.634.
		var collar_mesh := CylinderMesh.new()
		collar_mesh.top_radius = 0.056
		collar_mesh.bottom_radius = 0.068
		collar_mesh.height = 0.24
		collar_mesh.radial_segments = 8
		_add_hull_mesh(
			boom,
			"MuzzleCollar",
			collar_mesh,
			dark_gunmetal.duplicate() as StandardMaterial3D,
			Vector3(0.0, 2.626, -6.46),
			Vector3(-PI * 0.5, 0.0, 0.0)
		)

		# 2. Beveled leading-edge armor ribs along the inward-facing & side spine of the wingtip boom
		# (z = -2.35..-5.55), catching crisp sunlight so all 3 wingtips read cleanly through cockpit glass.
		var spine_rib := BoxMesh.new()
		spine_rib.size = Vector3(0.088, 0.065, 3.15)
		_add_hull_mesh(
			boom,
			"LeadingEdgeSpineRib",
			spine_rib,
			light_durasteel.duplicate() as StandardMaterial3D,
			Vector3(0.0, 2.548, -3.96),
			Vector3(0.018, 0.0, 0.0)
		)

		for side in [-1.0, 1.0]:
			var cheek_rib := BoxMesh.new()
			cheek_rib.size = Vector3(0.042, 0.054, 2.45)
			_add_hull_mesh(
				boom,
				"ArmorCheekRib_%s" % ("L" if side < 0.0 else "R"),
				cheek_rib,
				accent_trim.duplicate() as StandardMaterial3D,
				Vector3(side * 0.082, 2.592, -4.32),
				Vector3(0.012, 0.0, side * 0.42)
			)

			var fairing_fin := BoxMesh.new()
			fairing_fin.size = Vector3(0.036, 0.11, 0.62)
			_add_hull_mesh(
				boom,
				"ShroudVane_%s" % ("L" if side < 0.0 else "R"),
				fairing_fin,
				dark_gunmetal.duplicate() as StandardMaterial3D,
				Vector3(side * 0.098, 2.615, -5.78),
				Vector3(0.0, 0.0, side * 0.25)
			)

		# 3. Wingtip navigation strobe bezel + micro beacon at z = -5.45 (visible from cockpit & exterior).
		var bezel_mesh := BoxMesh.new()
		bezel_mesh.size = Vector3(0.078, 0.052, 0.16)
		_add_hull_mesh(
			boom,
			"NavStrobeBezel",
			bezel_mesh,
			dark_gunmetal.duplicate() as StandardMaterial3D,
			Vector3(0.0, 2.515, -5.45),
			Vector3.ZERO
		)

		var strobe_col := strobe_colors[i]
		var lens_mat := StandardMaterial3D.new()
		lens_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lens_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lens_mat.albedo_color = Color(strobe_col.r * 2.2, strobe_col.g * 2.2, strobe_col.b * 2.2, 1.0)

		var lens_mesh := SphereMesh.new()
		lens_mesh.radius = 0.030
		lens_mesh.height = 0.060
		lens_mesh.radial_segments = 10
		lens_mesh.rings = 6

		var lens_inst := MeshInstance3D.new()
		lens_inst.name = "NavStrobeLens"
		lens_inst.mesh = lens_mesh
		lens_inst.material_override = lens_mat
		lens_inst.position = Vector3(0.0, 2.495, -5.45)
		lens_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		boom.add_child(lens_inst)

		var halo_mat := StandardMaterial3D.new()
		halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		halo_mat.albedo_color = Color(strobe_col.r * 1.15, strobe_col.g * 1.15, strobe_col.b * 1.15, 0.34)

		var halo_mesh := SphereMesh.new()
		halo_mesh.radius = 0.072
		halo_mesh.height = 0.144
		halo_mesh.radial_segments = 10
		halo_mesh.rings = 6

		var halo_inst := MeshInstance3D.new()
		halo_inst.name = "NavStrobeHalo"
		halo_inst.mesh = halo_mesh
		halo_inst.material_override = halo_mat
		halo_inst.position = Vector3(0.0, 2.495, -5.45)
		halo_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		boom.add_child(halo_inst)

		_wingtip_strobes.append({
			"lens_inst": lens_inst,
			"lens_mat": lens_mat,
			"halo_inst": halo_inst,
			"halo_mat": halo_mat,
			"base_color": strobe_col,
			"is_strobe": (i == 0),
			"phase": float(i) * 1.35,
		})


func _update_wingtip_strobes(cloak_amount: float) -> void:
	var cloak_vis := pow(clampf(1.0 - cloak_amount * 1.25, 0.0, 1.0), 2.2)
	var show_strobes := cloak_vis > 0.01

	for strobe in _wingtip_strobes:
		var lens_inst := strobe["lens_inst"] as MeshInstance3D
		var halo_inst := strobe["halo_inst"] as MeshInstance3D
		lens_inst.visible = show_strobes
		halo_inst.visible = show_strobes
		if not show_strobes:
			continue

		var base_col: Color = strobe["base_color"]
		var is_strobe: bool = strobe["is_strobe"]
		var phase: float = strobe["phase"]
		var pulse: float
		if is_strobe:
			# Crisp aviation double-flash strobe on dorsal tip.
			var cyc := fmod(_cloak_time + phase, 1.6)
			var f1 := exp(-pow((cyc - 0.12) / 0.045, 2.0))
			var f2 := exp(-pow((cyc - 0.30) / 0.045, 2.0))
			pulse = 0.28 + 1.35 * maxf(f1, f2)
		else:
			# Steady Imperial port/starboard wingtip nav beacon with gentle heartbeat.
			pulse = 0.72 + 0.34 * (0.5 + 0.5 * sin(_cloak_time * 3.8 + phase))

		var intensity := pulse * cloak_vis
		var lens_mat := strobe["lens_mat"] as StandardMaterial3D
		lens_mat.albedo_color = Color(
			base_col.r * 2.1 * intensity,
			base_col.g * 2.1 * intensity,
			base_col.b * 2.1 * intensity,
			clampf(cloak_vis, 0.0, 1.0)
		)

		var halo_mat := strobe["halo_mat"] as StandardMaterial3D
		halo_mat.albedo_color = Color(
			base_col.r * 1.15 * intensity,
			base_col.g * 1.15 * intensity,
			base_col.b * 1.15 * intensity,
			clampf(0.36 * intensity, 0.0, 0.72)
		)
		var halo_scale := lerpf(0.75, 1.25, clampf(pulse * 0.65, 0.0, 1.0))
		halo_inst.scale = Vector3.ONE * halo_scale


# ==============================================================================
# REALISTIC VOLUMETRIC 3-PORT ION ENGINE ASSEMBLIES
# ==============================================================================
func _build_engine_plumes() -> void:
	var engine_root := Node3D.new()
	engine_root.name = "IonEnginePlumes"
	add_child(engine_root)

	# Build smooth open-ended procedural tapered jet cones (UV.y = 0 at nozzle throat -> 1 at tail).
	var core_jet_mesh := _create_tapered_jet_mesh(0.26, 0.04, 1.0, 28, 18)
	var outer_jet_mesh := _create_tapered_jet_mesh(0.48, 0.14, 1.0, 28, 18)
	var shroud_mesh := _create_nozzle_shroud_mesh(0.36, 0.31, 0.26, 0.28, 20)

	var shroud_base_mat := _make_pbr_material(Color(0.11, 0.125, 0.15, 1.0), 0.82, 0.32)
	var vane_base_mat := _make_pbr_material(Color(0.19, 0.21, 0.24, 1.0), 0.76, 0.36)

	for i in range(GameConfig.ENGINE_PORTS.size()):
		var port_pos := GameConfig.ENGINE_PORTS[i]
		var port_anchor := Node3D.new()
		port_anchor.name = "EnginePort_%d" % i
		port_anchor.position = port_pos
		engine_root.add_child(port_anchor)

		# a) Recessed dark gunmetal thruster shroud ring + 4 thruster vectoring vanes.
		var shroud_inst := _add_hull_mesh(
			port_anchor,
			"ThrusterShroud",
			shroud_mesh,
			shroud_base_mat.duplicate() as StandardMaterial3D,
			Vector3(0.0, 0.0, -0.02),
			Vector3.ZERO
		)
		shroud_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

		for v_idx in range(4):
			var v_ang := float(v_idx) * (PI * 0.5) + PI * 0.25
			var vane_mesh := BoxMesh.new()
			vane_mesh.size = Vector3(0.045, 0.09, 0.20)
			var vane_pos := Vector3(cos(v_ang) * 0.31, sin(v_ang) * 0.31, -0.03)
			_add_hull_mesh(
				port_anchor,
				"ThrusterVane_%d" % v_idx,
				vane_mesh,
				vane_base_mat.duplicate() as StandardMaterial3D,
				vane_pos,
				Vector3(0.0, 0.0, v_ang + PI * 0.5)
			)

		# Recessed hot inner glowing plasma core aperture (HDR emission ~2.2 pulsing with throttle).
		var aperture_mesh := SphereMesh.new()
		aperture_mesh.radius = 0.25
		aperture_mesh.height = 0.50
		aperture_mesh.radial_segments = 20
		aperture_mesh.rings = 10

		var aperture_mat := StandardMaterial3D.new()
		aperture_mat.albedo_color = Color(0.95, 0.26, 0.06, 1.0)
		aperture_mat.metallic = 0.0
		aperture_mat.roughness = 0.32
		aperture_mat.emission_enabled = true
		aperture_mat.emission = Color(1.0, 0.38, 0.10, 1.0)
		aperture_mat.emission_energy_multiplier = 2.2

		var aperture_inst := MeshInstance3D.new()
		aperture_inst.name = "PlasmaCoreAperture"
		aperture_inst.mesh = aperture_mesh
		aperture_inst.position = Vector3(0.0, 0.0, -0.05)
		aperture_inst.scale = Vector3(1.0, 1.0, 0.22)
		aperture_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		port_anchor.add_child(aperture_inst)
		_register_procedural_hull_mesh(aperture_inst, aperture_mat, true, true, false)

		var phase_off := float(i) * 2.094395

		# b) Inner Mach-Diamond Core Jet (radius 0.26 -> 0.04, length 0.55m -> 3.2m -> 6.4m on boost).
		var core_mat := ShaderMaterial.new()
		core_mat.shader = _ion_thruster_shader
		core_mat.set_shader_parameter("core_color", Vector3(3.4, 1.85, 0.85))
		core_mat.set_shader_parameter("mid_color", Vector3(2.8, 0.42, 0.08))
		core_mat.set_shader_parameter("outer_color", Vector3(1.1, 0.08, 0.02))
		core_mat.set_shader_parameter("boost_color", Vector3(0.55, 0.95, 2.8))
		core_mat.set_shader_parameter("throttle_drive", 0.5)
		core_mat.set_shader_parameter("boost_amount", 0.0)
		core_mat.set_shader_parameter("cloak_fade", 1.0)
		core_mat.set_shader_parameter("time_scale", 20.0)
		core_mat.set_shader_parameter("diamond_count", 4.5)
		core_mat.set_shader_parameter("intensity", 0.92)
		core_mat.set_shader_parameter("edge_power", 1.58)
		core_mat.set_shader_parameter("noise_amount", 0.30)
		core_mat.set_shader_parameter("diamond_strength", 1.25)
		core_mat.set_shader_parameter("phase_offset", phase_off)

		var core_inst := MeshInstance3D.new()
		core_inst.name = "MachDiamondCoreJet"
		core_inst.mesh = core_jet_mesh
		core_inst.material_override = core_mat
		core_inst.position = Vector3(0.0, 0.0, -0.04)
		core_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		port_anchor.add_child(core_inst)

		# c) Outer Feathered Plasma Exhaust Envelope (radius 0.48 -> 0.14, length 0.8m -> 4.8m -> 8.5m on boost).
		var outer_mat := ShaderMaterial.new()
		outer_mat.shader = _ion_thruster_shader
		outer_mat.set_shader_parameter("core_color", Vector3(2.15, 0.72, 0.22))
		outer_mat.set_shader_parameter("mid_color", Vector3(1.75, 0.24, 0.05))
		outer_mat.set_shader_parameter("outer_color", Vector3(0.85, 0.06, 0.015))
		outer_mat.set_shader_parameter("boost_color", Vector3(0.50, 0.88, 2.75))
		outer_mat.set_shader_parameter("throttle_drive", 0.5)
		outer_mat.set_shader_parameter("boost_amount", 0.0)
		outer_mat.set_shader_parameter("cloak_fade", 1.0)
		outer_mat.set_shader_parameter("time_scale", 15.5)
		outer_mat.set_shader_parameter("diamond_count", 3.5)
		outer_mat.set_shader_parameter("intensity", 0.42)
		outer_mat.set_shader_parameter("edge_power", 1.92)
		outer_mat.set_shader_parameter("noise_amount", 0.55)
		outer_mat.set_shader_parameter("diamond_strength", 0.42)
		outer_mat.set_shader_parameter("phase_offset", phase_off + 1.15)

		var outer_inst := MeshInstance3D.new()
		outer_inst.name = "OuterPlasmaEnvelope"
		outer_inst.mesh = outer_jet_mesh
		outer_inst.material_override = outer_mat
		outer_inst.position = Vector3(0.0, 0.0, -0.02)
		outer_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		port_anchor.add_child(outer_inst)

		_engine_plumes.append({
			"core_inst": core_inst,
			"core_mat": core_mat,
			"outer_inst": outer_inst,
			"outer_mat": outer_mat,
			"phase_offset": phase_off,
		})

	# d) Soft aft OmniLight3D tinted warm Imperial ion red-orange (restrained energy 0.4..1.8).
	_aft_engine_light = OmniLight3D.new()
	_aft_engine_light.name = "AftIonLight"
	_aft_engine_light.position = Vector3(0.0, -0.04, 5.45)
	_aft_engine_light.light_color = Color(1.0, 0.30, 0.09, 1.0)
	_aft_engine_light.light_energy = 0.75
	_aft_engine_light.omni_range = 7.4
	_aft_engine_light.omni_attenuation = 1.6
	_aft_engine_light.shadow_enabled = false
	engine_root.add_child(_aft_engine_light)


func _update_engine_plumes(cloak_fade: float) -> void:
	var show_plumes := cloak_fade > 0.008
	var t := _smoothed_throttle
	var b := _smoothed_boost

	# Smooth idle simmering down near throttle <= 0.02, cruise 0.5..1.0, boost -> 1.8.
	var throttle_drive := lerpf(0.0, 1.05, t) + b * 0.75
	var core_len := lerpf(0.55, 3.2, t)
	core_len = lerpf(core_len, 6.4, b)
	var outer_len := lerpf(0.80, 4.8, t)
	outer_len = lerpf(outer_len, 8.5, b)

	# When landed/idling down (throttle <= 0.02), tighten plume slightly to a warm simmering nozzle ember.
	var idle_shrink := _smoothstep(0.0, 0.08, t)
	var width_scale := lerpf(0.76, 1.04, idle_shrink) * lerpf(1.0, 1.14, b)

	for plume in _engine_plumes:
		var core_inst := plume["core_inst"] as MeshInstance3D
		var outer_inst := plume["outer_inst"] as MeshInstance3D
		core_inst.visible = show_plumes
		outer_inst.visible = show_plumes
		if not show_plumes:
			continue

		var phase_off: float = plume["phase_offset"]
		var len_jitter := 1.0 + (0.045 * sin(_cloak_time * 36.0 + phase_off) + 0.025 * cos(_cloak_time * 58.0 - phase_off)) * (0.25 + 0.75 * idle_shrink)
		var rad_jitter := 1.0 + 0.025 * sin(_cloak_time * 28.0 + phase_off)
		var cloak_len := lerpf(0.22, 1.0, cloak_fade)

		core_inst.scale = Vector3(
			width_scale * rad_jitter,
			width_scale * rad_jitter,
			maxf(0.18, core_len * len_jitter * cloak_len)
		)
		outer_inst.scale = Vector3(
			width_scale * lerpf(1.0, 1.12, b) * rad_jitter,
			width_scale * lerpf(1.0, 1.12, b) * rad_jitter,
			maxf(0.24, outer_len * len_jitter * cloak_len)
		)

		var core_mat := plume["core_mat"] as ShaderMaterial
		core_mat.set_shader_parameter("throttle_drive", throttle_drive)
		core_mat.set_shader_parameter("boost_amount", b)
		core_mat.set_shader_parameter("cloak_fade", cloak_fade)

		var outer_mat := plume["outer_mat"] as ShaderMaterial
		outer_mat.set_shader_parameter("throttle_drive", throttle_drive)
		outer_mat.set_shader_parameter("boost_amount", b)
		outer_mat.set_shader_parameter("cloak_fade", cloak_fade)

	if _aft_engine_light != null:
		var light_flicker := 1.0 + 0.045 * sin(_cloak_time * 31.0)
		var base_energy := lerpf(0.40, 1.35, t)
		base_energy = lerpf(base_energy, 1.80, b)
		_aft_engine_light.light_energy = base_energy * cloak_fade * light_flicker
		_aft_engine_light.light_color = Color(1.0, 0.30, 0.09, 1.0).lerp(Color(0.88, 0.56, 0.38, 1.0), b * 0.45)
		_aft_engine_light.visible = _aft_engine_light.light_energy > 0.02


func _create_tapered_jet_mesh(
	radius_start: float,
	radius_end: float,
	length: float,
	radial_segments: int,
	axial_rings: int
) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for r in range(axial_rings):
		var v0 := float(r) / float(axial_rings)
		var v1 := float(r + 1) / float(axial_rings)
		var z0 := v0 * length
		var z1 := v1 * length
		# Smooth supersonic expansion-taper curve from nozzle throat (v=0) to tail (v=1).
		var rad0 := _jet_profile_radius(radius_start, radius_end, v0)
		var rad1 := _jet_profile_radius(radius_start, radius_end, v1)
		var slope_z := (rad0 - rad1) / maxf(z1 - z0, 0.0001)

		for s in range(radial_segments):
			var u0 := float(s) / float(radial_segments)
			var u1 := float(s + 1) / float(radial_segments)
			var a0 := u0 * TAU
			var a1 := u1 * TAU

			var c0 := cos(a0)
			var s0 := sin(a0)
			var c1 := cos(a1)
			var s1 := sin(a1)

			var n0 := Vector3(c0, s0, slope_z).normalized()
			var n1 := Vector3(c1, s1, slope_z).normalized()

			var p00 := Vector3(c0 * rad0, s0 * rad0, z0)
			var p10 := Vector3(c1 * rad0, s1 * rad0, z0)
			var p01 := Vector3(c0 * rad1, s0 * rad1, z1)
			var p11 := Vector3(c1 * rad1, s1 * rad1, z1)

			st.set_normal(n0)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)

			st.set_normal(n0)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p01)

			st.set_normal(n1)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)

			st.set_normal(n0)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)

			st.set_normal(n1)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)

			st.set_normal(n1)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p10)

	return st.commit()


func _jet_profile_radius(r_start: float, r_end: float, v: float) -> float:
	# Slight nozzle plume pinch/belly near throat then smooth taper to feathered exhaust tail.
	var bulge := sin(v * PI) * 0.06 * r_start * (1.0 - v)
	return lerpf(r_start, r_end, pow(v, 0.88)) + bulge


func _create_nozzle_shroud_mesh(
	outer_r_front: float,
	outer_r_back: float,
	inner_r: float,
	depth: float,
	segments: int
) -> ArrayMesh:
	# Hollow cylindrical thruster bell/shroud with outer wall, beveled aft lip, and recessed inner sleeve.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var z_front := -depth * 0.65
	var z_back := depth * 0.35

	for s in range(segments):
		var a0 := (float(s) / float(segments)) * TAU
		var a1 := (float(s + 1) / float(segments)) * TAU
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)

		var of0 := Vector3(c0 * outer_r_front, s0 * outer_r_front, z_front)
		var of1 := Vector3(c1 * outer_r_front, s1 * outer_r_front, z_front)
		var ob0 := Vector3(c0 * outer_r_back, s0 * outer_r_back, z_back)
		var ob1 := Vector3(c1 * outer_r_back, s1 * outer_r_back, z_back)

		var ib0 := Vector3(c0 * inner_r, s0 * inner_r, z_back)
		var ib1 := Vector3(c1 * inner_r, s1 * inner_r, z_back)
		var if0 := Vector3(c0 * inner_r, s0 * inner_r, z_front)
		var if1 := Vector3(c1 * inner_r, s1 * inner_r, z_front)

		var n_out0 := Vector3(c0, s0, 0.18).normalized()
		var n_out1 := Vector3(c1, s1, 0.18).normalized()
		var n_in0 := Vector3(-c0, -s0, 0.0).normalized()
		var n_in1 := Vector3(-c1, -s1, 0.0).normalized()
		var n_lip := Vector3(0.0, 0.0, 1.0)

		# Outer wall (clockwise front-facing for Godot CULL_BACK)
		_add_quad(st, of0, ob0, ob1, of1, n_out0, n_out0, n_out1, n_out1)
		# Aft lip ring
		_add_quad(st, ob0, ib0, ib1, ob1, n_lip, n_lip, n_lip, n_lip)
		# Inner recessed throat wall
		_add_quad(st, ib0, if0, if1, ib1, n_in0, n_in0, n_in1, n_in1)

	return st.commit()


func _add_quad(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	n0: Vector3,
	n1: Vector3,
	n2: Vector3,
	n3: Vector3
) -> void:
	st.set_normal(n0)
	st.add_vertex(p0)
	st.set_normal(n1)
	st.add_vertex(p1)
	st.set_normal(n2)
	st.add_vertex(p2)

	st.set_normal(n0)
	st.add_vertex(p0)
	st.set_normal(n2)
	st.add_vertex(p2)
	st.set_normal(n3)
	st.add_vertex(p3)


# ==============================================================================
# ANIMATED RETRACTABLE IMPERIAL LANDING GEAR
# ==============================================================================
func _build_landing_gear() -> void:
	_gear_root = Node3D.new()
	_gear_root.name = "ImperialLandingGear"
	add_child(_gear_root)

	var strut_specs: Array[Dictionary] = [
		{
			"name": "NoseSkid",
			"mount": Vector3(0.0, -0.95, -1.65),
			"pad_size": Vector3(0.56, 0.09, 0.72),
			"upper_radius": 0.085,
			"piston_radius": 0.048,
			"upper_len": 0.78,
			"brace_dir_x": 0.0,
		},
		{
			"name": "PortMainSkid",
			"mount": Vector3(-1.85, -1.05, 0.95),
			"pad_size": Vector3(0.62, 0.10, 0.84),
			"upper_radius": 0.095,
			"piston_radius": 0.054,
			"upper_len": 0.74,
			"brace_dir_x": 1.0,
		},
		{
			"name": "StarboardMainSkid",
			"mount": Vector3(1.85, -1.05, 0.95),
			"pad_size": Vector3(0.62, 0.10, 0.84),
			"upper_radius": 0.095,
			"piston_radius": 0.054,
			"upper_len": 0.74,
			"brace_dir_x": -1.0,
		},
	]

	var armor_mat_base := _make_pbr_material(Color(0.22, 0.25, 0.29, 1.0), 0.72, 0.36)
	var dark_collar_base := _make_pbr_material(Color(0.11, 0.125, 0.15, 1.0), 0.78, 0.34)
	var chrome_mat_base := _make_pbr_material(Color(0.84, 0.87, 0.91, 1.0), 0.94, 0.14)
	var pad_mat_base := _make_pbr_material(Color(0.14, 0.16, 0.19, 1.0), 0.66, 0.44)

	for spec in strut_specs:
		var mount_pos: Vector3 = spec["mount"]
		var pad_size: Vector3 = spec["pad_size"]
		var upper_radius: float = spec["upper_radius"]
		var piston_radius: float = spec["piston_radius"]
		var upper_len: float = spec["upper_len"]
		var brace_dir_x: float = spec["brace_dir_x"]

		var strut_anchor := Node3D.new()
		strut_anchor.name = spec["name"]
		strut_anchor.position = mount_pos
		_gear_root.add_child(strut_anchor)

		# Fixed ventral bay housing collar at hull underside.
		var bay_mesh := BoxMesh.new()
		bay_mesh.size = Vector3(0.38, 0.12, 0.44)
		_add_hull_mesh(
			strut_anchor,
			"BayCollar",
			bay_mesh,
			dark_collar_base.duplicate() as StandardMaterial3D,
			Vector3(0.0, 0.04, 0.0),
			Vector3.ZERO,
			false
		)

		# Articulated deployable assembly (hidden cleanly when retracted inside hull).
		var deploy_assembly := Node3D.new()
		deploy_assembly.name = "DeployAssembly"
		strut_anchor.add_child(deploy_assembly)

		# Upper armored hydraulic cylinder
		var upper_pivot := Node3D.new()
		upper_pivot.name = "UpperCylinderPivot"
		deploy_assembly.add_child(upper_pivot)

		var upper_cyl_mesh := CylinderMesh.new()
		upper_cyl_mesh.top_radius = upper_radius * 1.08
		upper_cyl_mesh.bottom_radius = upper_radius
		upper_cyl_mesh.height = upper_len
		upper_cyl_mesh.radial_segments = 12
		_add_hull_mesh(
			upper_pivot,
			"UpperCylinder",
			upper_cyl_mesh,
			armor_mat_base.duplicate() as StandardMaterial3D,
			Vector3(0.0, -upper_len * 0.5, 0.0),
			Vector3.ZERO,
			true
		)

		var collar_ring_mesh := CylinderMesh.new()
		collar_ring_mesh.top_radius = upper_radius * 1.28
		collar_ring_mesh.bottom_radius = upper_radius * 1.22
		collar_ring_mesh.height = 0.10
		collar_ring_mesh.radial_segments = 12
		_add_hull_mesh(
			upper_pivot,
			"HydraulicSealCollar",
			collar_ring_mesh,
			dark_collar_base.duplicate() as StandardMaterial3D,
			Vector3(0.0, -upper_len + 0.05, 0.0),
			Vector3.ZERO,
			true
		)

		# Side diagonal brace for aft main skids
		if absf(brace_dir_x) > 0.1:
			var brace_mesh := BoxMesh.new()
			brace_mesh.size = Vector3(0.065, 0.68, 0.09)
			_add_hull_mesh(
				upper_pivot,
				"InboardBrace",
				brace_mesh,
				dark_collar_base.duplicate() as StandardMaterial3D,
				Vector3(brace_dir_x * 0.24, -upper_len * 0.45, 0.0),
				Vector3(0.0, 0.0, brace_dir_x * 0.54),
				true
			)

		# Telescoping chrome piston rod (scaled dynamically so top stays cleanly seated inside upper cylinder).
		var piston_rod_mesh := CylinderMesh.new()
		piston_rod_mesh.top_radius = piston_radius
		piston_rod_mesh.bottom_radius = piston_radius
		piston_rod_mesh.height = 1.0
		piston_rod_mesh.radial_segments = 12
		var piston_rod_inst := _add_hull_mesh(
			upper_pivot,
			"ChromePistonRod",
			piston_rod_mesh,
			chrome_mat_base.duplicate() as StandardMaterial3D,
			Vector3(0.0, -upper_len * 0.5, 0.0),
			Vector3.ZERO,
			true
		)

		# Wide magnetic deck-lock footpad mounted at bottom of piston (bottom face rests at y = -2.55).
		var footpad_node := Node3D.new()
		footpad_node.name = "MagneticFootpad"
		upper_pivot.add_child(footpad_node)

		var pad_mesh := BoxMesh.new()
		pad_mesh.size = pad_size
		_add_hull_mesh(
			footpad_node,
			"FootpadBase",
			pad_mesh,
			pad_mat_base.duplicate() as StandardMaterial3D,
			Vector3(0.0, pad_size.y * 0.5, 0.0),
			Vector3.ZERO,
			true
		)

		var ankle_mesh := BoxMesh.new()
		ankle_mesh.size = Vector3(pad_size.x * 0.42, 0.10, pad_size.z * 0.38)
		_add_hull_mesh(
			footpad_node,
			"AnkleClevis",
			ankle_mesh,
			armor_mat_base.duplicate() as StandardMaterial3D,
			Vector3(0.0, pad_size.y + 0.04, 0.0),
			Vector3.ZERO,
			true
		)

		# Subtle amber magnetic deck-lock indicator strips on footpad flanks (registered for seamless cloak).
		var lock_mat := StandardMaterial3D.new()
		lock_mat.albedo_color = Color(0.95, 0.62, 0.14, 1.0)
		lock_mat.emission_enabled = true
		lock_mat.emission = Color(1.0, 0.65, 0.16, 1.0)
		lock_mat.emission_energy_multiplier = 0.0
		lock_mat.roughness = 0.35

		var strip_mesh := BoxMesh.new()
		strip_mesh.size = Vector3(pad_size.x + 0.015, 0.024, pad_size.z * 0.42)
		var strip_inst := MeshInstance3D.new()
		strip_inst.name = "MagLockStrip"
		strip_inst.mesh = strip_mesh
		strip_inst.position = Vector3(0.0, pad_size.y * 0.55, 0.0)
		strip_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		footpad_node.add_child(strip_inst)
		_register_procedural_hull_mesh(strip_inst, lock_mat, false, false, true)

		# Exact vertical drop from mount_pos.y down to ground contact y = -SHIP_GEAR_GROUND_OFFSET.
		var full_drop := absf(-GameConfig.SHIP_GEAR_GROUND_OFFSET - mount_pos.y)

		_gear_struts.append({
			"deploy_assembly": deploy_assembly,
			"upper_pivot": upper_pivot,
			"piston_rod_inst": piston_rod_inst,
			"footpad_node": footpad_node,
			"lock_mat": lock_mat,
			"upper_len": upper_len,
			"pad_height": pad_size.y,
			"full_drop": full_drop,
			"is_nose": (absf(brace_dir_x) < 0.1),
		})

	# Undercarriage landing floodlights (warm amber SpotLight3Ds active when gear_amount > 0.3).
	var light_configs: Array[Dictionary] = [
		{
			"name": "NoseLandingFloodlight",
			"pos": Vector3(0.0, -1.04, -1.48),
			"rot_deg": Vector3(-82.0, 0.0, 0.0),
		},
		{
			"name": "AftLandingFloodlight",
			"pos": Vector3(0.0, -1.08, 0.72),
			"rot_deg": Vector3(-90.0, 0.0, 0.0),
		},
	]
	for cfg in light_configs:
		var spot := SpotLight3D.new()
		spot.name = cfg["name"]
		spot.position = cfg["pos"]
		spot.rotation_degrees = cfg["rot_deg"]
		spot.light_color = Color(1.0, 0.78, 0.44, 1.0)
		spot.light_energy = 0.0
		spot.spot_range = 10.5
		spot.spot_attenuation = 1.45
		spot.spot_angle = 52.0
		spot.spot_angle_attenuation = 1.25
		spot.shadow_enabled = false
		spot.visible = false
		_gear_root.add_child(spot)
		_landing_lights.append(spot)


func _apply_landing_gear_pose() -> void:
	if _gear_struts.is_empty():
		return

	var g := clampf(_gear_amount, 0.0, 1.0)
	var show_gear := g > 0.01

	# Phase 1 (0.0 -> 0.55): upper hydraulic housing lowers from bay & straightens vertical.
	# Phase 2 (0.25 -> 1.0): telescoping chrome piston extends footpad squarely to y = -2.55.
	var upper_t := _smoothstep(0.0, 0.55, g)
	var piston_t := _smoothstep(0.22, 1.0, g)
	var lock_glow := _smoothstep(0.75, 1.0, g)

	for strut in _gear_struts:
		var deploy_assembly := strut["deploy_assembly"] as Node3D
		deploy_assembly.visible = show_gear
		if not show_gear:
			continue

		var upper_pivot := strut["upper_pivot"] as Node3D
		var piston_rod_inst := strut["piston_rod_inst"] as MeshInstance3D
		var footpad_node := strut["footpad_node"] as Node3D
		var lock_mat := strut["lock_mat"] as StandardMaterial3D
		var upper_len: float = strut["upper_len"]
		var pad_height: float = strut["pad_height"]
		var full_drop: float = strut["full_drop"]
		var is_nose: bool = strut["is_nose"]

		# Upper cylinder translates out of hull recess (y = +upper_len * 0.75 -> 0.0) and levels vertical.
		var upper_y := lerpf(upper_len * 0.75, 0.0, upper_t)
		var cant_rad := (1.0 - upper_t) * (deg_to_rad(-18.0) if is_nose else deg_to_rad(14.0))
		upper_pivot.position = Vector3(0.0, upper_y, 0.0)
		upper_pivot.rotation = Vector3(cant_rad, 0.0, 0.0)

		# Footpad bottom rests at local y = -full_drop when g == 1.0 (i.e. ship-local y = -2.55 exact).
		var retracted_foot_y := -upper_len * 0.86
		var foot_y := lerpf(retracted_foot_y, -full_drop, piston_t)
		footpad_node.position = Vector3(0.0, foot_y, 0.0)
		footpad_node.rotation = Vector3(-cant_rad, 0.0, 0.0)

		# Size piston rod cleanly from inside upper cylinder down to footpad clevis (never pokes through top).
		var rod_top_y := -upper_len * 0.45
		var rod_bot_y := foot_y + pad_height
		var rod_h := maxf(0.08, rod_top_y - rod_bot_y)
		piston_rod_inst.scale = Vector3(1.0, rod_h, 1.0)
		piston_rod_inst.position = Vector3(0.0, (rod_top_y + rod_bot_y) * 0.5, 0.0)

		lock_mat.emission_energy_multiplier = lock_glow * 1.15


# ==============================================================================
# ANIMATED VENTRAL ELEVATOR EXIT HATCH
# ==============================================================================
func _build_elevator_hatch() -> void:
	_hatch_root = Node3D.new()
	_hatch_root.name = "VentralElevatorHatch"
	add_child(_hatch_root)

	var top_pos := GameConfig.SHIP_HATCH_LOCAL_TOP
	var frame_mat := _make_pbr_material(Color(0.14, 0.16, 0.19, 1.0), 0.76, 0.36)
	var door_mat := _make_pbr_material(Color(0.24, 0.27, 0.31, 1.0), 0.68, 0.38)
	var column_outer_mat := _make_pbr_material(Color(0.18, 0.20, 0.24, 1.0), 0.78, 0.32)
	var column_inner_mat := _make_pbr_material(Color(0.80, 0.84, 0.88, 1.0), 0.92, 0.16)
	var grate_mat := _make_pbr_material(Color(0.20, 0.23, 0.27, 1.0), 0.72, 0.42)

	# 1. Recessed Imperial boarding shaft collar around ventral opening.
	var shaft_collar := CylinderMesh.new()
	shaft_collar.top_radius = 1.04
	shaft_collar.bottom_radius = 1.04
	shaft_collar.height = 0.34
	shaft_collar.radial_segments = 8
	shaft_collar.cap_bottom = false
	_add_hull_mesh(
		_hatch_root,
		"BoardingShaftCollar",
		shaft_collar,
		frame_mat.duplicate() as StandardMaterial3D,
		Vector3(top_pos.x, top_pos.y + 0.14, top_pos.z),
		Vector3(0.0, PI / 8.0, 0.0),
		false
	)

	# 2. Twin hinged ventral armored bay doors (swing open during open_amount 0.0 -> 0.35).
	_hatch_left_door_hinge = Node3D.new()
	_hatch_left_door_hinge.name = "LeftHatchDoorHinge"
	_hatch_left_door_hinge.position = Vector3(top_pos.x - 0.96, top_pos.y - 0.04, top_pos.z)
	_hatch_root.add_child(_hatch_left_door_hinge)

	var left_door_mesh := BoxMesh.new()
	left_door_mesh.size = Vector3(0.95, 0.055, 1.88)
	_add_hull_mesh(
		_hatch_left_door_hinge,
		"LeftHatchDoor",
		left_door_mesh,
		door_mat.duplicate() as StandardMaterial3D,
		Vector3(0.475, 0.0, 0.0),
		Vector3.ZERO,
		true
	)

	var rib_mesh := BoxMesh.new()
	rib_mesh.size = Vector3(0.76, 0.025, 0.14)
	_add_hull_mesh(
		_hatch_left_door_hinge,
		"LeftDoorRibFore",
		rib_mesh,
		frame_mat.duplicate() as StandardMaterial3D,
		Vector3(0.48, -0.032, -0.45),
		Vector3.ZERO,
		true
	)
	_add_hull_mesh(
		_hatch_left_door_hinge,
		"LeftDoorRibAft",
		rib_mesh,
		frame_mat.duplicate() as StandardMaterial3D,
		Vector3(0.48, -0.032, 0.45),
		Vector3.ZERO,
		true
	)

	_hatch_right_door_hinge = Node3D.new()
	_hatch_right_door_hinge.name = "RightHatchDoorHinge"
	_hatch_right_door_hinge.position = Vector3(top_pos.x + 0.96, top_pos.y - 0.04, top_pos.z)
	_hatch_root.add_child(_hatch_right_door_hinge)

	var right_door_mesh := BoxMesh.new()
	right_door_mesh.size = Vector3(0.95, 0.055, 1.88)
	_add_hull_mesh(
		_hatch_right_door_hinge,
		"RightHatchDoor",
		right_door_mesh,
		door_mat.duplicate() as StandardMaterial3D,
		Vector3(-0.475, 0.0, 0.0),
		Vector3.ZERO,
		true
	)
	_add_hull_mesh(
		_hatch_right_door_hinge,
		"RightDoorRibFore",
		rib_mesh,
		frame_mat.duplicate() as StandardMaterial3D,
		Vector3(-0.48, -0.032, -0.45),
		Vector3.ZERO,
		true
	)
	_add_hull_mesh(
		_hatch_right_door_hinge,
		"RightDoorRibAft",
		rib_mesh,
		frame_mat.duplicate() as StandardMaterial3D,
		Vector3(-0.48, -0.032, 0.45),
		Vector3.ZERO,
		true
	)

	# 3. Warm recessed Imperial interior boarding shaft light (active when open_amount > 0.1).
	_hatch_shaft_light = OmniLight3D.new()
	_hatch_shaft_light.name = "BoardingShaftLight"
	_hatch_shaft_light.position = Vector3(top_pos.x, top_pos.y + 0.16, top_pos.z)
	_hatch_shaft_light.light_color = Color(1.0, 0.84, 0.58, 1.0)
	_hatch_shaft_light.light_energy = 0.0
	_hatch_shaft_light.omni_range = 6.4
	_hatch_shaft_light.omni_attenuation = 1.45
	_hatch_shaft_light.shadow_enabled = false
	_hatch_shaft_light.visible = false
	_hatch_root.add_child(_hatch_shaft_light)

	# 4. Telescoping central hydraulic lift column (outer housing + inner chrome ram).
	var outer_col_mesh := CylinderMesh.new()
	outer_col_mesh.top_radius = 0.135
	outer_col_mesh.bottom_radius = 0.135
	outer_col_mesh.height = 1.0
	outer_col_mesh.radial_segments = 14
	_hatch_column_outer = _add_hull_mesh(
		_hatch_root,
		"LiftColumnOuter",
		outer_col_mesh,
		column_outer_mat,
		top_pos,
		Vector3.ZERO,
		true
	)

	var inner_col_mesh := CylinderMesh.new()
	inner_col_mesh.top_radius = 0.085
	inner_col_mesh.bottom_radius = 0.085
	inner_col_mesh.height = 1.0
	inner_col_mesh.radial_segments = 14
	_hatch_column_inner = _add_hull_mesh(
		_hatch_root,
		"LiftColumnInner",
		inner_col_mesh,
		column_inner_mat,
		top_pos,
		Vector3.ZERO,
		true
	)

	# 5. Sturdy octagonal Imperial grated boarding platform (radius 0.95m, top surface at node origin).
	_elevator_platform_node = Node3D.new()
	_elevator_platform_node.name = "ElevatorPlatform"
	_elevator_platform_node.position = top_pos
	_hatch_root.add_child(_elevator_platform_node)

	var deck_mesh := CylinderMesh.new()
	deck_mesh.top_radius = 0.95
	deck_mesh.bottom_radius = 0.91
	deck_mesh.height = ELEVATOR_PLATFORM_THICKNESS
	deck_mesh.radial_segments = 8
	_add_hull_mesh(
		_elevator_platform_node,
		"OctagonalPlatformDeck",
		deck_mesh,
		grate_mat,
		Vector3(0.0, -ELEVATOR_PLATFORM_THICKNESS * 0.5, 0.0),
		Vector3(0.0, PI / 8.0, 0.0),
		true
	)

	# Raised Imperial deck grating tread slats across top surface.
	for slat_idx in range(-2, 3):
		var z_off := float(slat_idx) * 0.28
		var span := sqrt(maxf(0.05, 0.80 * 0.80 - z_off * z_off)) * 2.0
		var slat_mesh := BoxMesh.new()
		slat_mesh.size = Vector3(span, 0.012, 0.065)
		_add_hull_mesh(
			_elevator_platform_node,
			"GrateSlat_%d" % (slat_idx + 2),
			slat_mesh,
			frame_mat.duplicate() as StandardMaterial3D,
			Vector3(0.0, 0.005, z_off),
			Vector3.ZERO,
			true
		)

	# Subtle glowing cyan/amber safety edge rim strips around the 8 octagonal sides.
	var edge_radius := 0.95 * cos(PI / 8.0)
	var edge_len := 2.0 * 0.95 * sin(PI / 8.0) * 0.82
	for edge_idx in range(8):
		var edge_ang := float(edge_idx) * (TAU / 8.0)
		var is_amber := (edge_idx == 0 or edge_idx == 2 or edge_idx == 4 or edge_idx == 6)
		var rim_col := Color(1.0, 0.68, 0.16, 1.0) if is_amber else Color(0.18, 0.86, 1.0, 1.0)

		var rim_mat := StandardMaterial3D.new()
		rim_mat.albedo_color = rim_col
		rim_mat.emission_enabled = true
		rim_mat.emission = rim_col
		rim_mat.emission_energy_multiplier = 0.0
		rim_mat.roughness = 0.3

		var rim_mesh := BoxMesh.new()
		rim_mesh.size = Vector3(edge_len, 0.018, 0.022)
		var rim_inst := MeshInstance3D.new()
		rim_inst.name = "SafetyRimStrip_%d" % edge_idx
		rim_inst.mesh = rim_mesh
		rim_inst.position = Vector3(
			sin(edge_ang) * (edge_radius + 0.006),
			-0.014,
			cos(edge_ang) * (edge_radius + 0.006)
		)
		rim_inst.rotation.y = edge_ang
		rim_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_elevator_platform_node.add_child(rim_inst)
		_register_procedural_hull_mesh(rim_inst, rim_mat, false, false, true)
		_elevator_rim_materials.append(rim_mat)

	# 6. StaticBody3D collision directly attached to the moving elevator platform.
	_elevator_platform_body = StaticBody3D.new()
	_elevator_platform_body.name = "ElevatorPlatformBody"
	_elevator_platform_node.add_child(_elevator_platform_body)

	var plat_shape_node := CollisionShape3D.new()
	plat_shape_node.name = "ElevatorPlatformCollider"
	var plat_cyl := CylinderShape3D.new()
	plat_cyl.radius = 0.96
	plat_cyl.height = 0.08
	plat_shape_node.shape = plat_cyl
	plat_shape_node.position = Vector3(0.0, -0.04, 0.0)
	_elevator_platform_body.add_child(plat_shape_node)
	_landed_collision_shapes.append(plat_shape_node)


func _apply_elevator_hatch_pose() -> void:
	if _elevator_platform_node == null:
		return

	var o := clampf(_hatch_amount, 0.0, 1.0)
	var door_t := _smoothstep(0.0, 0.35, o)
	var lift_t := _smoothstep(0.20, 1.0, o)

	# Twin hinged doors swing downward and slightly outward cleanly (clear of hangar deck).
	var swing_rad := door_t * deg_to_rad(102.0)
	if _hatch_left_door_hinge != null:
		_hatch_left_door_hinge.rotation.z = -swing_rad
	if _hatch_right_door_hinge != null:
		_hatch_right_door_hinge.rotation.z = swing_rad

	# Lower octagonal boarding platform smoothly from SHIP_HATCH_LOCAL_TOP -> SHIP_HATCH_LOCAL_BOTTOM.
	var top_pos := GameConfig.SHIP_HATCH_LOCAL_TOP
	var bot_pos := GameConfig.SHIP_HATCH_LOCAL_BOTTOM
	var plat_pos := top_pos.lerp(bot_pos, lift_t)
	_elevator_platform_node.position = plat_pos

	var show_lift := o > 0.02
	_elevator_platform_node.visible = show_lift

	# Scale telescoping hydraulic lift column stages cleanly between ceiling & descending platform.
	var drop_dist := maxf(top_pos.y - plat_pos.y, 0.02)
	if _hatch_column_outer != null:
		_hatch_column_outer.visible = show_lift and drop_dist > 0.05
		var outer_h := clampf(drop_dist * 0.56, 0.05, 1.05)
		_hatch_column_outer.scale = Vector3(1.0, outer_h, 1.0)
		_hatch_column_outer.position = Vector3(top_pos.x, top_pos.y - outer_h * 0.5, top_pos.z)

	if _hatch_column_inner != null:
		_hatch_column_inner.visible = show_lift and drop_dist > 0.05
		_hatch_column_inner.scale = Vector3(1.0, drop_dist, 1.0)
		_hatch_column_inner.position = Vector3(top_pos.x, top_pos.y - drop_dist * 0.5, top_pos.z)


func _update_auxiliary_lights(cloak_fade: float) -> void:
	# Undercarriage landing floodlights active only when gear_amount > 0.3.
	var gear_light_t := _smoothstep(0.30, 0.85, _gear_amount) * cloak_fade
	for spot in _landing_lights:
		spot.light_energy = gear_light_t * 1.45
		spot.visible = spot.light_energy > 0.02

	# Warm recessed boarding shaft light active when hatch open_amount > 0.1.
	var hatch_light_t := _smoothstep(0.10, 0.45, _hatch_amount) * cloak_fade
	if _hatch_shaft_light != null:
		_hatch_shaft_light.light_energy = hatch_light_t * 1.45
		_hatch_shaft_light.visible = _hatch_shaft_light.light_energy > 0.02

	# Glowing cyan/amber safety rim strips on elevator platform.
	var rim_energy := _smoothstep(0.15, 0.55, _hatch_amount) * 1.35 * cloak_fade
	for rim_mat in _elevator_rim_materials:
		rim_mat.emission_energy_multiplier = rim_energy


# ==============================================================================
# LANDED STATIC COLLISION (WALKING PILOT SUPPORT)
# ==============================================================================
func _build_landed_hull_collision() -> void:
	_landed_hull_body = StaticBody3D.new()
	_landed_hull_body.name = "LandedHullCollisionBody"
	add_child(_landed_hull_body)

	# Keep the ventral boarding corridor (y = -2.55..-0.78 around elevator pad) clear so the
	# walking pilot can step smoothly under the belly onto the elevator platform, while blocking
	# walking through the fuselage body, lower wing blades, and deployed landing skids.
	var box_specs: Array[Dictionary] = [
		# Central cockpit & aft reactor hull above headroom (y >= -0.74)
		{"name": "FuselageHullBox", "pos": Vector3(0.0, 0.32, 1.10), "size": Vector3(2.35, 2.12, 6.20)},
		# Deployed landing skid strut blockers
		{"name": "NoseSkidCollider", "pos": Vector3(0.0, -1.78, -1.65), "size": Vector3(0.62, 1.54, 0.78)},
		{"name": "PortSkidCollider", "pos": Vector3(-1.85, -1.80, 0.95), "size": Vector3(0.68, 1.50, 0.90)},
		{"name": "StbdSkidCollider", "pos": Vector3(1.85, -1.80, 0.95), "size": Vector3(0.68, 1.50, 0.90)},
		# Lower port & starboard forward wing outer blades
		{"name": "PortLowerWingCollider", "pos": Vector3(-2.35, -1.15, -3.55), "size": Vector3(0.75, 1.35, 5.40)},
		{"name": "StbdLowerWingCollider", "pos": Vector3(2.35, -1.15, -3.55), "size": Vector3(0.75, 1.35, 5.40)},
	]

	for spec in box_specs:
		var shape_node := CollisionShape3D.new()
		shape_node.name = spec["name"]
		var box := BoxShape3D.new()
		box.size = spec["size"]
		shape_node.shape = box
		shape_node.position = spec["pos"]
		_landed_hull_body.add_child(shape_node)
		_landed_collision_shapes.append(shape_node)


func _apply_landed_collision() -> void:
	var layer_val := 1 if _landed_collision_enabled else 0
	if _landed_hull_body != null:
		_landed_hull_body.collision_layer = layer_val
		_landed_hull_body.collision_mask = layer_val
	if _elevator_platform_body != null:
		_elevator_platform_body.collision_layer = layer_val
		_elevator_platform_body.collision_mask = layer_val
	for shape_node in _landed_collision_shapes:
		if shape_node != null:
			shape_node.disabled = not _landed_collision_enabled


func _build_fire_flash_light() -> void:
	_fire_flash_light = OmniLight3D.new()
	_fire_flash_light.name = "CannonFireFlashLight"
	_fire_flash_light.position = Vector3(0.0, 0.15, -2.4)
	_fire_flash_light.light_color = Color(0.25, 1.0, 0.32, 1.0)
	_fire_flash_light.light_energy = 0.0
	_fire_flash_light.omni_range = 8.5
	_fire_flash_light.omni_attenuation = 1.4
	_fire_flash_light.shadow_enabled = false
	_fire_flash_light.visible = false
	add_child(_fire_flash_light)


# ==============================================================================
# HELPERS
# ==============================================================================
func _make_pbr_material(albedo: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	return mat


func _add_hull_mesh(
	parent: Node3D,
	mesh_name: String,
	mesh: Mesh,
	opaque_mat: StandardMaterial3D,
	local_pos: Vector3,
	local_rot: Vector3,
	is_dynamic: bool = false,
	local_scale: Vector3 = Vector3.ONE
) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = mesh_name
	inst.mesh = mesh
	inst.position = local_pos
	inst.rotation = local_rot
	inst.scale = local_scale
	parent.add_child(inst)
	_register_procedural_hull_mesh(inst, opaque_mat, false, false, is_dynamic)
	return inst


func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	if is_equal_approx(edge0, edge1):
		return 1.0 if x >= edge1 else 0.0
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _get_transform_relative_to_ship(node: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != self:
		if current is Node3D:
			xform = (current as Node3D).transform * xform
		current = current.get_parent()
	return xform


func _has_ancestor_or_self_named(node: Node, token: String) -> bool:
	var current: Node = node
	while current != null and current != _model_root:
		if current.name.contains(token):
			return true
		current = current.get_parent()
	return false
