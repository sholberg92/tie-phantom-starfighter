class_name TiePhantomShip
extends Node3D

const CLOAK_HULL_SHADER_PATH := "res://shaders/cloak_hull.gdshader"
const CLOAK_GLASS_SHADER_PATH := "res://shaders/cloak_glass.gdshader"
const CLOAK_SWAP_THRESHOLD := 0.005

var _model_root: Node3D = null
var _muzzle_markers: Array[Marker3D] = []

var _hull_surfaces: Array[Dictionary] = []
var _glass_materials: Array[ShaderMaterial] = []
var _engine_plumes: Array[Dictionary] = []
var _aft_engine_light: OmniLight3D = null
var _fire_flash_light: OmniLight3D = null

var _cloak_hull_shader: Shader = null
var _cloak_glass_shader: Shader = null

var _camera_mode: int = GameConfig.CameraMode.CHASE
var _cockpit_view: float = 0.0
var _cloak_time: float = 0.0
var _using_cloak_materials: bool = false


func _ready() -> void:
	_cloak_hull_shader = load(CLOAK_HULL_SHADER_PATH) as Shader
	_cloak_glass_shader = load(CLOAK_GLASS_SHADER_PATH) as Shader

	_build_model()
	_build_muzzle_markers()
	_build_engine_plumes()
	_build_fire_flash_light()

	# Apply any camera mode set before _ready().
	set_camera_mode(_camera_mode)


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


func update_visuals(
	delta: float,
	cloak_amount: float,
	throttle: float,
	is_boosting: bool,
	fire_flash: float
) -> void:
	var clamped_cloak := clampf(cloak_amount, 0.0, 1.0)
	var clamped_throttle := clampf(throttle, 0.0, 1.0)
	var clamped_flash := clampf(fire_flash, 0.0, 1.0)

	_cloak_time = fmod(_cloak_time + maxf(delta, 0.0), 10000.0)

	# Keep crisp opaque PBR materials active whenever visible (zero transparent sorting artifacts).
	var want_cloak_materials := clamped_cloak > CLOAK_SWAP_THRESHOLD
	if want_cloak_materials != _using_cloak_materials:
		_swap_hull_materials(want_cloak_materials)

	var engine_drive := lerpf(0.55, 1.45, clamped_throttle) * (1.55 if is_boosting else 1.0)
	var engine_cloak_fade := pow(1.0 - clamped_cloak, 1.65)
	var ion_pulse := 1.0 + 0.06 * sin(_cloak_time * 34.0) + 0.035 * cos(_cloak_time * 53.0)

	for entry in _hull_surfaces:
		var is_engine: bool = entry["is_engine_glow"]
		if _using_cloak_materials:
			var cloak_mat := entry["cloak_mat"] as ShaderMaterial
			cloak_mat.set_shader_parameter("cloak_amount", clamped_cloak)
			cloak_mat.set_shader_parameter("cloak_time", _cloak_time)
			cloak_mat.set_shader_parameter("cockpit_view", _cockpit_view)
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

	for glass_mat in _glass_materials:
		glass_mat.set_shader_parameter("cockpit_mode", _cockpit_view)
		glass_mat.set_shader_parameter("cloak_amount", clamped_cloak)
		glass_mat.set_shader_parameter("cloak_time", _cloak_time)
		glass_mat.set_shader_parameter("fire_flash", clamped_flash)

	_update_engine_plumes(clamped_throttle, is_boosting, engine_cloak_fade)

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
		mat.emission_energy_multiplier = 1.85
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


func _build_engine_plumes() -> void:
	var engine_root := Node3D.new()
	engine_root.name = "IonEnginePlumes"
	add_child(engine_root)

	for i in range(GameConfig.ENGINE_PORTS.size()):
		var port_pos := GameConfig.ENGINE_PORTS[i]
		var port_anchor := Node3D.new()
		port_anchor.name = "EnginePort_%d" % i
		port_anchor.position = port_pos
		engine_root.add_child(port_anchor)

		# Inner bright white-red nozzle disc (squashed sphere reads cleanly from every angle).
		var disc_mesh := SphereMesh.new()
		disc_mesh.radius = 0.165
		disc_mesh.height = 0.33
		disc_mesh.radial_segments = 16
		disc_mesh.rings = 8

		var disc_mat := _create_additive_plume_material(Color(2.4, 1.15, 0.62, 0.95))
		var disc_inst := MeshInstance3D.new()
		disc_inst.name = "NozzleDisc"
		disc_inst.mesh = disc_mesh
		disc_inst.material_override = disc_mat
		disc_inst.scale = Vector3(1.0, 1.0, 0.22)
		disc_inst.position = Vector3(0.0, 0.0, 0.02)
		disc_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		port_anchor.add_child(disc_inst)

		# Core plasma cone (extends straight aft along +Z from z = 0).
		var core_pivot := Node3D.new()
		core_pivot.name = "PlasmaCorePivot"
		port_anchor.add_child(core_pivot)

		var core_mesh := CylinderMesh.new()
		core_mesh.bottom_radius = 0.135
		core_mesh.top_radius = 0.012
		core_mesh.height = 1.0
		core_mesh.radial_segments = 16
		core_mesh.rings = 1
		core_mesh.cap_top = false
		core_mesh.cap_bottom = false

		var core_mat := _create_additive_plume_material(Color(2.2, 0.56, 0.14, 0.88))
		var core_inst := MeshInstance3D.new()
		core_inst.name = "PlasmaCore"
		core_inst.mesh = core_mesh
		core_inst.material_override = core_mat
		core_inst.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		core_inst.position = Vector3(0.0, 0.0, 0.5)
		core_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core_pivot.add_child(core_inst)

		# Soft outer thruster plume cone.
		var outer_pivot := Node3D.new()
		outer_pivot.name = "OuterPlumePivot"
		port_anchor.add_child(outer_pivot)

		var outer_mesh := CylinderMesh.new()
		outer_mesh.bottom_radius = 0.225
		outer_mesh.top_radius = 0.025
		outer_mesh.height = 1.0
		outer_mesh.radial_segments = 16
		outer_mesh.rings = 1
		outer_mesh.cap_top = false
		outer_mesh.cap_bottom = false

		var outer_mat := _create_additive_plume_material(Color(1.45, 0.26, 0.06, 0.42))
		var outer_inst := MeshInstance3D.new()
		outer_inst.name = "OuterPlume"
		outer_inst.mesh = outer_mesh
		outer_inst.material_override = outer_mat
		outer_inst.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		outer_inst.position = Vector3(0.0, 0.0, 0.5)
		outer_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		outer_pivot.add_child(outer_inst)

		_engine_plumes.append({
			"anchor": port_anchor,
			"disc_inst": disc_inst,
			"disc_mat": disc_mat,
			"core_pivot": core_pivot,
			"core_mat": core_mat,
			"outer_pivot": outer_pivot,
			"outer_mat": outer_mat,
			"phase_offset": float(i) * 2.094395,
		})

	# Imperial aft ion OmniLight3D illuminating the rear hull & tri-wings.
	_aft_engine_light = OmniLight3D.new()
	_aft_engine_light.name = "AftIonLight"
	_aft_engine_light.position = Vector3(0.0, -0.04, 5.42)
	_aft_engine_light.light_color = Color(1.0, 0.28, 0.08, 1.0)
	_aft_engine_light.light_energy = 2.6
	_aft_engine_light.omni_range = 7.8
	_aft_engine_light.omni_attenuation = 1.55
	_aft_engine_light.shadow_enabled = false
	engine_root.add_child(_aft_engine_light)


func _create_additive_plume_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	return mat


func _update_engine_plumes(throttle: float, is_boosting: bool, cloak_fade: float) -> void:
	var visible_plumes := cloak_fade > 0.01
	var boost_mult := 1.65 if is_boosting else 1.0
	var base_core_len := lerpf(0.45, 1.75, throttle) * boost_mult
	var base_outer_len := lerpf(0.75, 2.85, throttle) * boost_mult
	var base_width := lerpf(0.82, 1.18, throttle) * (1.22 if is_boosting else 1.0)
	var brightness := lerpf(0.65, 1.35, throttle) * (1.45 if is_boosting else 1.0) * cloak_fade

	for plume in _engine_plumes:
		var anchor := plume["anchor"] as Node3D
		anchor.visible = visible_plumes
		if not visible_plumes:
			continue

		var phase_off: float = plume["phase_offset"]
		var flicker := 1.0 + 0.09 * sin(_cloak_time * 38.0 + phase_off) + 0.05 * cos(_cloak_time * 61.0 - phase_off)
		var width_flicker := 1.0 + 0.04 * sin(_cloak_time * 29.0 + phase_off)

		var core_pivot := plume["core_pivot"] as Node3D
		core_pivot.scale = Vector3(
			base_width * width_flicker,
			base_width * width_flicker,
			maxf(0.05, base_core_len * flicker * lerpf(0.2, 1.0, cloak_fade))
		)

		var outer_pivot := plume["outer_pivot"] as Node3D
		outer_pivot.scale = Vector3(
			base_width * (1.06 if is_boosting else 1.0) * width_flicker,
			base_width * (1.06 if is_boosting else 1.0) * width_flicker,
			maxf(0.08, base_outer_len * flicker * lerpf(0.2, 1.0, cloak_fade))
		)

		var disc_inst := plume["disc_inst"] as MeshInstance3D
		var disc_scale := lerpf(0.85, 1.18, throttle) * (1.16 if is_boosting else 1.0) * (0.96 + 0.06 * flicker)
		disc_inst.scale = Vector3(disc_scale, disc_scale, 0.22 * disc_scale)

		var disc_mat := plume["disc_mat"] as StandardMaterial3D
		disc_mat.albedo_color = Color(
			2.4 * brightness * flicker,
			(1.35 if is_boosting else 1.05) * brightness * flicker,
			(0.85 if is_boosting else 0.52) * brightness * flicker,
			clampf(0.95 * cloak_fade, 0.0, 1.0)
		)

		var core_mat := plume["core_mat"] as StandardMaterial3D
		core_mat.albedo_color = Color(
			2.1 * brightness * flicker,
			(0.74 if is_boosting else 0.50) * brightness * flicker,
			(0.24 if is_boosting else 0.12) * brightness * flicker,
			clampf(0.88 * cloak_fade, 0.0, 1.0)
		)

		var outer_mat := plume["outer_mat"] as StandardMaterial3D
		outer_mat.albedo_color = Color(
			1.45 * brightness,
			0.28 * brightness,
			0.06 * brightness,
			clampf(0.42 * cloak_fade, 0.0, 1.0)
		)

	if _aft_engine_light != null:
		var light_flicker := 1.0 + 0.07 * sin(_cloak_time * 32.0)
		_aft_engine_light.light_energy = lerpf(1.4, 3.8, throttle) * (1.55 if is_boosting else 1.0) * cloak_fade * light_flicker
		_aft_engine_light.visible = _aft_engine_light.light_energy > 0.02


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
