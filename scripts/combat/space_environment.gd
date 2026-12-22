class_name SpaceEnvironment
extends Node3D

const STAR_DESTROYER_POS: Vector3 = Vector3(-420.0, -90.0, -1080.0)
const STAR_DESTROYER_ROT_DEG: Vector3 = Vector3(5.0, 138.0, -4.0)
const STAR_DESTROYER_SCALE: float = 65.0

const DUST_COUNT: int = 260
const DUST_BOX_SIZE: float = 160.0
const DUST_HALF_SIZE: float = 80.0

const SUN_DIRECTION: Vector3 = Vector3(0.54, 0.36, -0.76)

class AsteroidRecord:
	var node: MeshInstance3D
	var angular_vel: Vector3

var _star_destroyer_root: Node3D
var _engine_glow_mats: Array[StandardMaterial3D] = []
var _engine_light: OmniLight3D
var _bridge_beacons: Array[StandardMaterial3D] = []
var _pylon_rings: Array[Node3D] = []
var _asteroids: Array[AsteroidRecord] = []

var _dust_multimesh_instance: MultiMeshInstance3D
var _dust_multimesh: MultiMesh
var _dust_mat: StandardMaterial3D
var _dust_positions: PackedVector3Array = PackedVector3Array()

var _elapsed: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 19770525
	_setup_world_environment_and_lights()
	_setup_star_destroyer()
	_setup_distant_planet_and_moon()
	_setup_asteroid_belt()
	_setup_training_pylons()
	_setup_space_dust()


func _setup_world_environment_and_lights() -> void:
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.name = "StarWarsWorldEnvironment"
	add_child(world_env)

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.96
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_strength = 0.65
	env.glow_bloom = 0.02
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.85
	env.glow_hdr_scale = 1.5
	env.set_glow_level(0, 0.85)
	env.set_glow_level(1, 0.60)
	env.set_glow_level(2, 0.28)
	env.set_glow_level(3, 0.08)
	env.set_glow_level(4, 0.0)
	env.set_glow_level(5, 0.0)
	env.set_glow_level(6, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.10, 0.14, 0.22)
	env.ambient_light_energy = 0.38

	var sky_shader: Shader = Shader.new()
	sky_shader.code = """
shader_type sky;

uniform vec3 sun_dir = vec3(0.54, 0.36, -0.76);

float hash31(vec3 p) {
	p = fract(p * vec3(443.8975, 397.2973, 491.1871));
	p += dot(p, p.yxz + 19.19);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yxz + 19.19);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float noise3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 4; i++) {
		v += a * noise3d(p);
		p = p * 2.08 + vec3(13.7, -7.3, 5.1);
		a *= 0.48;
	}
	return v;
}

vec3 star_layer(vec3 dir, float scale, float threshold, float size_sharpness, float brightness) {
	vec3 p = dir * scale;
	vec3 cell = floor(p);
	vec3 local = fract(p) - 0.5;
	vec3 rnd = hash33(cell);
	if (rnd.x < threshold) {
		return vec3(0.0);
	}
	vec3 offset = (rnd - 0.5) * 0.62;
	float d = length(local - offset);
	float core = exp(-d * d * size_sharpness);
	float twinkle = 0.88 + 0.12 * sin(TIME * (1.2 + rnd.y * 3.0) + rnd.z * 62.83);

	// Realistic star color temperature palette (blue-white, crisp white, warm gold)
	vec3 tint = mix(vec3(0.72, 0.85, 1.0), vec3(1.0, 0.97, 0.90), rnd.y);
	tint = mix(tint, vec3(1.0, 0.78, 0.54), smoothstep(0.72, 1.0, rnd.z));
	float mag = pow((rnd.x - threshold) / (1.0 - threshold), 1.45);
	return tint * core * brightness * (0.45 + 1.4 * mag) * twinkle;
}

void sky() {
	vec3 dir = normalize(EYEDIR);

	// Deep Imperial outer-rim void base
	vec3 col = vec3(0.005, 0.008, 0.016);

	// Subtle oblique galactic dust & nebula band (indigo / teal / warm amber)
	vec3 band_normal = normalize(vec3(0.28, 0.84, 0.46));
	float band_dist = abs(dot(dir, band_normal));
	float band_mask = exp(-band_dist * band_dist * 6.5);

	float n1 = fbm(dir * 3.2 + vec3(1.5, -0.8, 2.3));
	float n2 = fbm(dir * 6.5 - vec3(2.1, 1.4, -1.7));
	float dust_lane = smoothstep(0.38, 0.72, n2);

	vec3 indigo_neb = vec3(0.035, 0.055, 0.145) * smoothstep(0.32, 0.82, n1);
	vec3 teal_neb = vec3(0.018, 0.085, 0.115) * smoothstep(0.45, 0.86, n2);
	vec3 amber_neb = vec3(0.115, 0.055, 0.025) * smoothstep(0.55, 0.92, n1 * n2 * 1.45);

	col += (indigo_neb + teal_neb * 0.75 + amber_neb * 0.55) * band_mask * (1.15 - 0.45 * dust_lane);
	col += indigo_neb * 0.18;

	// Multi-layered crisp seamless 3D starfield
	col += star_layer(dir, 130.0, 0.955, 58.0, 2.3);
	col += star_layer(dir, 260.0, 0.935, 72.0, 1.25);
	col += star_layer(dir, 460.0, 0.910, 86.0, 0.65);

	// Crisp distant rim sun (no screen-washing glare)
	vec3 s_dir = normalize(sun_dir);
	float s_dot = max(dot(dir, s_dir), 0.0);
	float sun_disc = smoothstep(0.99945, 0.99988, s_dot);
	float sun_halo = pow(s_dot, 90.0) * 0.14 + pow(s_dot, 450.0) * 0.45;
	col += vec3(1.0, 0.86, 0.64) * sun_halo;
	col += vec3(2.1, 1.95, 1.60) * sun_disc;

	COLOR = col;
}
"""

	var sky_mat: ShaderMaterial = ShaderMaterial.new()
	sky_mat.shader = sky_shader
	sky_mat.set_shader_parameter("sun_dir", SUN_DIRECTION.normalized())

	var sky: Sky = Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	world_env.environment = env

	# Key Sun DirectionalLight3D (warm-white, crisp hull sculpting without specular blowout)
	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.name = "KeySunLight"
	key_light.light_color = Color(1.0, 0.96, 0.90)
	key_light.light_energy = 1.65
	key_light.shadow_enabled = true
	key_light.directional_shadow_max_distance = 1200.0
	key_light.basis = Basis.looking_at(-SUN_DIRECTION.normalized(), Vector3.UP)
	add_child(key_light)

	# Cool Blue-Grey Fill DirectionalLight3D (opposite angle for rich panel depth)
	var fill_light: DirectionalLight3D = DirectionalLight3D.new()
	fill_light.name = "CoolFillLight"
	fill_light.light_color = Color(0.58, 0.74, 1.0)
	fill_light.light_energy = 0.42
	fill_light.shadow_enabled = false
	var fill_dir: Vector3 = Vector3(-SUN_DIRECTION.x, -0.25, -SUN_DIRECTION.z).normalized()
	fill_light.basis = Basis.looking_at(-fill_dir, Vector3.UP)
	add_child(fill_light)


func _setup_star_destroyer() -> void:
	_star_destroyer_root = Node3D.new()
	_star_destroyer_root.name = "ImperialStarDestroyer"
	_star_destroyer_root.position = STAR_DESTROYER_POS
	_star_destroyer_root.rotation_degrees = STAR_DESTROYER_ROT_DEG
	add_child(_star_destroyer_root)

	var packed: PackedScene = ResourceLoader.load(GameConfig.STAR_DESTROYER_MODEL_PATH) as PackedScene
	if packed != null:
		var isd_model: Node3D = packed.instantiate() as Node3D
		if isd_model != null:
			isd_model.name = "StarDestroyerHull"
			isd_model.scale = Vector3.ONE * STAR_DESTROYER_SCALE
			_star_destroyer_root.add_child(isd_model)
			_tune_star_destroyer_materials(isd_model)

	# Engine Bank at stern (verified raw GLB stern at local z = +8.179)
	var engine_bank: Node3D = Node3D.new()
	engine_bank.name = "IonEngineBank"
	_star_destroyer_root.add_child(engine_bank)

	var main_engines: Array[Vector3] = [
		Vector3(0.0, -0.35, 8.15),
		Vector3(-1.35, -0.35, 8.15),
		Vector3(1.35, -0.35, 8.15),
	]
	var secondary_engines: Array[Vector3] = [
		Vector3(-2.35, -0.22, 8.12),
		Vector3(-0.70, 0.28, 8.12),
		Vector3(0.70, 0.28, 8.12),
		Vector3(2.35, -0.22, 8.12),
	]

	var sphere_mesh: SphereMesh = SphereMesh.new()
	sphere_mesh.radius = 1.0
	sphere_mesh.height = 2.0
	sphere_mesh.radial_segments = 18
	sphere_mesh.rings = 12

	var plume_mesh: CylinderMesh = CylinderMesh.new()
	plume_mesh.top_radius = 0.85
	plume_mesh.bottom_radius = 0.12
	plume_mesh.height = 1.0
	plume_mesh.radial_segments = 16

	for idx: int in range(main_engines.size()):
		var world_local: Vector3 = main_engines[idx] * STAR_DESTROYER_SCALE
		var radius_m: float = 38.0 if idx == 0 else 33.0
		_add_ion_engine(engine_bank, world_local, radius_m, 125.0, sphere_mesh, plume_mesh)

	for sec_pos: Vector3 in secondary_engines:
		var world_local: Vector3 = sec_pos * STAR_DESTROYER_SCALE
		_add_ion_engine(engine_bank, world_local, 17.5, 65.0, sphere_mesh, plume_mesh)

	# Stern ambient ion light
	_engine_light = OmniLight3D.new()
	_engine_light.position = Vector3(0.0, -0.2, 9.2) * STAR_DESTROYER_SCALE
	_engine_light.light_color = Color(0.45, 0.85, 1.0)
	_engine_light.light_energy = 14.0
	_engine_light.omni_range = 420.0
	_engine_light.shadow_enabled = false
	engine_bank.add_child(_engine_light)

	# Bridge tower navigation beacons
	var beacon_positions: Array[Vector3] = [
		Vector3(-0.68, 2.55, 6.20) * STAR_DESTROYER_SCALE,
		Vector3(0.68, 2.55, 6.20) * STAR_DESTROYER_SCALE,
		Vector3(0.0, 3.05, 6.35) * STAR_DESTROYER_SCALE,
	]
	for b_idx: int in range(beacon_positions.size()):
		var b_mat: StandardMaterial3D = StandardMaterial3D.new()
		b_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		b_mat.emission_enabled = true
		var b_col: Color = Color(1.0, 0.22, 0.16) if b_idx < 2 else Color(0.75, 0.92, 1.0)
		b_mat.albedo_color = b_col
		b_mat.emission = b_col
		b_mat.emission_energy_multiplier = 3.8

		var b_mi: MeshInstance3D = MeshInstance3D.new()
		b_mi.mesh = sphere_mesh
		b_mi.material_override = b_mat
		b_mi.position = beacon_positions[b_idx]
		b_mi.scale = Vector3.ONE * 4.5
		b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_star_destroyer_root.add_child(b_mi)
		_bridge_beacons.append(b_mat)


func _add_ion_engine(
	parent: Node3D,
	local_pos: Vector3,
	core_radius: float,
	plume_len: float,
	sphere_mesh: SphereMesh,
	plume_mesh: CylinderMesh
) -> void:
	var core_mat: StandardMaterial3D = StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(0.82, 0.96, 1.0)
	core_mat.emission_enabled = true
	core_mat.emission = Color(0.68, 0.94, 1.0)
	core_mat.emission_energy_multiplier = 5.4

	var core_mi: MeshInstance3D = MeshInstance3D.new()
	core_mi.mesh = sphere_mesh
	core_mi.material_override = core_mat
	core_mi.position = local_pos
	core_mi.scale = Vector3(core_radius, core_radius, core_radius * 0.45)
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(core_mi)
	_engine_glow_mats.append(core_mat)

	var plume_mat: StandardMaterial3D = StandardMaterial3D.new()
	plume_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plume_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	plume_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	plume_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	plume_mat.albedo_color = Color(0.22, 0.74, 1.0, 0.34)
	plume_mat.emission_enabled = true
	plume_mat.emission = Color(0.24, 0.80, 1.0)
	plume_mat.emission_energy_multiplier = 2.6

	var plume_mi: MeshInstance3D = MeshInstance3D.new()
	plume_mi.mesh = plume_mesh
	plume_mi.material_override = plume_mat
	plume_mi.position = local_pos + Vector3(0.0, 0.0, plume_len * 0.5)
	plume_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	plume_mi.scale = Vector3(core_radius * 1.08, plume_len, core_radius * 1.08)
	plume_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(plume_mi)


func _tune_star_destroyer_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var surf_count: int = mi.mesh.get_surface_count()
			for s: int in range(surf_count):
				var mat: Material = mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var dup: StandardMaterial3D = mat.duplicate() as StandardMaterial3D
					dup.roughness = clampf(dup.roughness, 0.45, 0.88)
					dup.metallic = clampf(dup.metallic, 0.05, 0.48)
					# Prevent washed-out white hull while keeping iconic Imperial light-grey plating crisp
					if dup.albedo_color.v > 0.82:
						dup.albedo_color = dup.albedo_color.darkened(0.18)
					mi.set_surface_override_material(s, dup)
	for child: Node in node.get_children():
		_tune_star_destroyer_materials(child)


func _setup_distant_planet_and_moon() -> void:
	var planet_root: Node3D = Node3D.new()
	planet_root.name = "DistantRingedGasGiant"
	planet_root.position = Vector3(1650.0, 520.0, -2100.0)
	add_child(planet_root)

	# Banded gas giant with atmospheric rim scattering
	var planet_shader: Shader = Shader.new()
	planet_shader.code = """
shader_type spatial;
render_mode cull_back;

uniform vec3 sun_dir = vec3(0.54, 0.36, -0.76);

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float lat = UV.y * 2.0 - 1.0;

	float bands = sin(lat * 26.0) * 0.5 + 0.5;
	float sub_bands = sin(lat * 64.0 + sin(UV.x * 18.849) * 0.8) * 0.5 + 0.5;
	vec3 col_a = vec3(0.16, 0.25, 0.36);
	vec3 col_b = vec3(0.42, 0.36, 0.28);
	vec3 col_c = vec3(0.62, 0.54, 0.42);
	vec3 surf = mix(col_a, col_b, bands);
	surf = mix(surf, col_c, sub_bands * 0.38);

	float rim = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.2);
	ALBEDO = surf;
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
	EMISSION = vec3(0.14, 0.34, 0.58) * rim * 0.65;
}
"""
	var planet_mat: ShaderMaterial = ShaderMaterial.new()
	planet_mat.shader = planet_shader
	planet_mat.set_shader_parameter("sun_dir", SUN_DIRECTION.normalized())

	var planet_mesh: SphereMesh = SphereMesh.new()
	planet_mesh.radius = 360.0
	planet_mesh.height = 720.0
	planet_mesh.radial_segments = 48
	planet_mesh.rings = 32

	var planet_mi: MeshInstance3D = MeshInstance3D.new()
	planet_mi.mesh = planet_mesh
	planet_mi.material_override = planet_mat
	planet_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet_root.add_child(planet_mi)

	# Planetary ring annulus
	var ring_mesh: ArrayMesh = _create_ring_mesh(455.0, 820.0, 72)
	var ring_shader: Shader = Shader.new()
	ring_shader.code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_never;

void fragment() {
	float r = clamp(UV.y, 0.0, 1.0);
	float bands = 0.55 + 0.45 * sin(r * 42.0) * cos(r * 17.0);
	float cassini = 1.0 - smoothstep(0.56, 0.60, r) * (1.0 - smoothstep(0.63, 0.67, r));
	float edge = smoothstep(0.0, 0.08, r) * (1.0 - smoothstep(0.88, 1.0, r));
	vec3 col = mix(vec3(0.45, 0.42, 0.36), vec3(0.72, 0.66, 0.55), bands);
	ALBEDO = col;
	ROUGHNESS = 0.92;
	ALPHA = clamp(edge * cassini * (0.28 + 0.48 * bands), 0.0, 0.85);
}
"""
	var ring_mat: ShaderMaterial = ShaderMaterial.new()
	ring_mat.shader = ring_shader

	var ring_mi: MeshInstance3D = MeshInstance3D.new()
	ring_mi.mesh = ring_mesh
	ring_mi.material_override = ring_mat
	ring_mi.rotation_degrees = Vector3(24.0, -14.0, 18.0)
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet_root.add_child(ring_mi)

	# Companion rocky moon
	var moon_mesh: SphereMesh = SphereMesh.new()
	moon_mesh.radius = 68.0
	moon_mesh.height = 136.0
	moon_mesh.radial_segments = 28
	moon_mesh.rings = 18

	var moon_mat: StandardMaterial3D = StandardMaterial3D.new()
	moon_mat.albedo_color = Color(0.44, 0.45, 0.48)
	moon_mat.roughness = 0.94
	moon_mat.metallic = 0.05

	var moon_mi: MeshInstance3D = MeshInstance3D.new()
	moon_mi.mesh = moon_mesh
	moon_mi.material_override = moon_mat
	moon_mi.position = Vector3(-430.0, 130.0, 320.0)
	moon_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet_root.add_child(moon_mi)


func _create_ring_mesh(inner_r: float, outer_r: float, segments: int) -> ArrayMesh:
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var idx: PackedInt32Array = PackedInt32Array()

	for i: int in range(segments + 1):
		var u: float = float(i) / float(segments)
		var a: float = u * TAU
		var ca: float = cos(a)
		var sa: float = sin(a)

		verts.append(Vector3(ca * inner_r, 0.0, sa * inner_r))
		norms.append(Vector3.UP)
		uvs.append(Vector2(u, 0.0))

		verts.append(Vector3(ca * outer_r, 0.0, sa * outer_r))
		norms.append(Vector3.UP)
		uvs.append(Vector2(u, 1.0))

	for i: int in range(segments):
		var b: int = i * 2
		idx.append(b)
		idx.append(b + 1)
		idx.append(b + 3)

		idx.append(b)
		idx.append(b + 3)
		idx.append(b + 2)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx

	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _setup_asteroid_belt() -> void:
	var belt_root: Node3D = Node3D.new()
	belt_root.name = "AsteroidBelt"
	add_child(belt_root)

	var variants: Array[ArrayMesh] = [
		_create_faceted_asteroid_mesh(11, 1.0),
		_create_faceted_asteroid_mesh(23, 1.0),
		_create_faceted_asteroid_mesh(37, 1.0),
		_create_faceted_asteroid_mesh(53, 1.0),
	]

	var rock_mats: Array[StandardMaterial3D] = []
	var rock_colors: Array[Color] = [
		Color(0.22, 0.21, 0.20),
		Color(0.18, 0.19, 0.22),
		Color(0.26, 0.23, 0.19),
	]
	for rc: Color in rock_colors:
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.albedo_color = rc
		m.roughness = 0.93
		m.metallic = 0.08
		rock_mats.append(m)

	var placed: int = 0
	var attempts: int = 0
	while placed < 36 and attempts < 400:
		attempts += 1
		var side: float = -1.0 if (placed % 2 == 0) else 1.0
		var pos: Vector3 = Vector3(
			side * _rng.randf_range(115.0, 520.0) + _rng.randf_range(-40.0, 40.0),
			_rng.randf_range(-170.0, 170.0),
			_rng.randf_range(-720.0, 120.0)
		)

		# Guarantee clear player launch corridor (0,0,0) -> (0,0,-220)
		var closest_z: float = clampf(pos.z, -220.0, 0.0)
		var dist_to_corridor: float = pos.distance_to(Vector3(0.0, 0.0, closest_z))
		if dist_to_corridor < 105.0:
			continue

		# Keep clear of the Star Destroyer hull
		if pos.distance_to(STAR_DESTROYER_POS) < 230.0:
			continue

		var rock_mi: MeshInstance3D = MeshInstance3D.new()
		rock_mi.mesh = variants[placed % variants.size()]
		rock_mi.material_override = rock_mats[placed % rock_mats.size()]
		rock_mi.position = pos
		var base_s: float = _rng.randf_range(6.5, 28.0)
		rock_mi.scale = Vector3(
			base_s * _rng.randf_range(0.75, 1.35),
			base_s * _rng.randf_range(0.65, 1.25),
			base_s * _rng.randf_range(0.75, 1.35)
		)
		rock_mi.rotation = Vector3(
			_rng.randf_range(0.0, TAU),
			_rng.randf_range(0.0, TAU),
			_rng.randf_range(0.0, TAU)
		)
		belt_root.add_child(rock_mi)

		var rec: AsteroidRecord = AsteroidRecord.new()
		rec.node = rock_mi
		rec.angular_vel = Vector3(
			_rng.randf_range(-0.14, 0.14),
			_rng.randf_range(-0.18, 0.18),
			_rng.randf_range(-0.12, 0.12)
		)
		_asteroids.append(rec)
		placed += 1


func _create_faceted_asteroid_mesh(seed_val: int, radius: float) -> ArrayMesh:
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = seed_val

	var base_sphere: SphereMesh = SphereMesh.new()
	base_sphere.radius = radius
	base_sphere.height = radius * 2.0
	base_sphere.radial_segments = 10
	base_sphere.rings = 6

	var src_arrays: Array = base_sphere.get_mesh_arrays()
	var src_verts: PackedVector3Array = src_arrays[Mesh.ARRAY_VERTEX]
	var src_indices: PackedInt32Array = src_arrays[Mesh.ARRAY_INDEX]

	# Displace vertices deterministically by direction so seams stay welded
	var disp_verts: PackedVector3Array = PackedVector3Array()
	disp_verts.resize(src_verts.size())
	var axis_a: Vector3 = Vector3(local_rng.randf_range(-1.0, 1.0), local_rng.randf_range(-1.0, 1.0), local_rng.randf_range(-1.0, 1.0)).normalized()
	var axis_b: Vector3 = Vector3(local_rng.randf_range(-1.0, 1.0), local_rng.randf_range(-1.0, 1.0), local_rng.randf_range(-1.0, 1.0)).normalized()

	for i: int in range(src_verts.size()):
		var v: Vector3 = src_verts[i]
		var n: Vector3 = v.normalized()
		var d1: float = sin(n.dot(axis_a) * 5.2 + float(seed_val)) * 0.20
		var d2: float = cos(n.dot(axis_b) * 8.4 - float(seed_val) * 0.7) * 0.14
		var d3: float = sin((n.x * 6.0 + n.y * 7.0 - n.z * 5.0)) * 0.10
		disp_verts[i] = v * (1.0 + d1 + d2 + d3)

	# Build flat-faceted triangles for sharp space-rock lighting
	var out_verts: PackedVector3Array = PackedVector3Array()
	var out_norms: PackedVector3Array = PackedVector3Array()
	for t: int in range(0, src_indices.size(), 3):
		var a: Vector3 = disp_verts[src_indices[t]]
		var b: Vector3 = disp_verts[src_indices[t + 1]]
		var c: Vector3 = disp_verts[src_indices[t + 2]]
		# Godot CW front-face outward normal is (c - a) x (b - a)
		var raw_cross: Vector3 = (c - a).cross(b - a)
		if raw_cross.length_squared() < 0.000001:
			continue
		var face_n: Vector3 = raw_cross.normalized()
		out_verts.append(a)
		out_verts.append(b)
		out_verts.append(c)
		out_norms.append(face_n)
		out_norms.append(face_n)
		out_norms.append(face_n)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out_verts
	arrays[Mesh.ARRAY_NORMAL] = out_norms

	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _setup_training_pylons() -> void:
	var pylon_root: Node3D = Node3D.new()
	pylon_root.name = "ImperialTrainingPylons"
	add_child(pylon_root)

	var hull_mat: StandardMaterial3D = StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.20, 0.22, 0.26)
	hull_mat.roughness = 0.55
	hull_mat.metallic = 0.55

	var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(0.20, 0.85, 1.0)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.18, 0.86, 1.0)
	ring_mat.emission_energy_multiplier = 3.2

	var strobe_mat: StandardMaterial3D = StandardMaterial3D.new()
	strobe_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	strobe_mat.albedo_color = Color(1.0, 0.35, 0.12)
	strobe_mat.emission_enabled = true
	strobe_mat.emission = Color(1.0, 0.32, 0.10)
	strobe_mat.emission_energy_multiplier = 4.2

	var spire_mesh: CylinderMesh = CylinderMesh.new()
	spire_mesh.top_radius = 1.1
	spire_mesh.bottom_radius = 2.6
	spire_mesh.height = 36.0
	spire_mesh.radial_segments = 6

	var fin_mesh: BoxMesh = BoxMesh.new()
	fin_mesh.size = Vector3(10.0, 14.0, 0.75)

	var holo_ring_mesh: TorusMesh = TorusMesh.new()
	holo_ring_mesh.inner_radius = 4.2
	holo_ring_mesh.outer_radius = 4.7
	holo_ring_mesh.rings = 24
	holo_ring_mesh.ring_segments = 8

	var strobe_mesh: SphereMesh = SphereMesh.new()
	strobe_mesh.radius = 1.0
	strobe_mesh.height = 2.0

	var pylon_positions: Array[Vector3] = [
		Vector3(-95.0, -28.0, -170.0),
		Vector3(95.0, -28.0, -170.0),
		Vector3(-135.0, 32.0, -345.0),
		Vector3(135.0, 32.0, -345.0),
	]

	for p_pos: Vector3 in pylon_positions:
		var pylon: Node3D = Node3D.new()
		pylon.position = p_pos
		pylon_root.add_child(pylon)

		var spire: MeshInstance3D = MeshInstance3D.new()
		spire.mesh = spire_mesh
		spire.material_override = hull_mat
		pylon.add_child(spire)

		for f: int in range(3):
			var fin: MeshInstance3D = MeshInstance3D.new()
			fin.mesh = fin_mesh
			fin.material_override = hull_mat
			fin.rotation_degrees = Vector3(0.0, float(f) * 120.0, 0.0)
			pylon.add_child(fin)

		var ring_holder: Node3D = Node3D.new()
		ring_holder.position = Vector3(0.0, 9.0, 0.0)
		pylon.add_child(ring_holder)

		var ring_mi: MeshInstance3D = MeshInstance3D.new()
		ring_mi.mesh = holo_ring_mesh
		ring_mi.material_override = ring_mat
		ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_holder.add_child(ring_mi)
		_pylon_rings.append(ring_holder)

		var top_strobe: MeshInstance3D = MeshInstance3D.new()
		top_strobe.mesh = strobe_mesh
		top_strobe.material_override = strobe_mat
		top_strobe.position = Vector3(0.0, 19.0, 0.0)
		top_strobe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pylon.add_child(top_strobe)


func _setup_space_dust() -> void:
	var streak_mesh: BoxMesh = BoxMesh.new()
	streak_mesh.size = Vector3(0.065, 0.065, 1.0)

	_dust_mat = StandardMaterial3D.new()
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_dust_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_dust_mat.albedo_color = Color(0.75, 0.88, 1.0, 0.42)
	_dust_mat.emission_enabled = true
	_dust_mat.emission = Color(0.70, 0.88, 1.0)
	_dust_mat.emission_energy_multiplier = 1.6

	_dust_multimesh = MultiMesh.new()
	_dust_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_dust_multimesh.mesh = streak_mesh
	_dust_multimesh.instance_count = DUST_COUNT

	_dust_positions.resize(DUST_COUNT)
	for i: int in range(DUST_COUNT):
		var p: Vector3 = Vector3(
			_rng.randf_range(-DUST_HALF_SIZE, DUST_HALF_SIZE),
			_rng.randf_range(-DUST_HALF_SIZE, DUST_HALF_SIZE),
			_rng.randf_range(-DUST_HALF_SIZE, DUST_HALF_SIZE)
		)
		_dust_positions[i] = p
		_dust_multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))

	_dust_multimesh_instance = MultiMeshInstance3D.new()
	_dust_multimesh_instance.name = "SpaceDustStreaks"
	_dust_multimesh_instance.multimesh = _dust_multimesh
	_dust_multimesh_instance.material_override = _dust_mat
	_dust_multimesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust_multimesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_dust_multimesh_instance.extra_cull_margin = 10000.0
	add_child(_dust_multimesh_instance)


func get_star_destroyer_position() -> Vector3:
	if _star_destroyer_root != null:
		return _star_destroyer_root.global_position
	return STAR_DESTROYER_POS


func update_environment(delta: float, ship_pos: Vector3, ship_vel: Vector3, is_boosting: bool) -> void:
	_elapsed += delta

	# Gentle Star Destroyer ion engine pulse & bridge beacon blink
	var engine_pulse: float = 5.1 + 0.45 * sin(_elapsed * 5.2) + 0.20 * sin(_elapsed * 11.7)
	for emat: StandardMaterial3D in _engine_glow_mats:
		emat.emission_energy_multiplier = engine_pulse
	if _engine_light != null:
		_engine_light.light_energy = 12.5 + 2.2 * sin(_elapsed * 5.2)

	var beacon_blink: float = 1.4 + 3.2 * maxf(sin(_elapsed * 3.4), 0.0)
	for bmat: StandardMaterial3D in _bridge_beacons:
		bmat.emission_energy_multiplier = beacon_blink

	# Rotate Imperial training pylon holo rings
	for r_idx: int in range(_pylon_rings.size()):
		var ring: Node3D = _pylon_rings[r_idx]
		ring.rotate_y(delta * (0.9 if r_idx % 2 == 0 else -0.9))
		ring.rotate_x(delta * 0.35)

	# Slowly tumble flanking asteroids
	for rec: AsteroidRecord in _asteroids:
		rec.node.rotate_x(rec.angular_vel.x * delta)
		rec.node.rotate_y(rec.angular_vel.y * delta)
		rec.node.rotate_z(rec.angular_vel.z * delta)

	# Wrap & stretch dynamic space dust star-streaks around ship_pos
	var speed: float = ship_vel.length()
	var travel_dir: Vector3 = ship_vel / speed if speed > 1.0 else Vector3.FORWARD
	var up_ref: Vector3 = Vector3.UP if absf(travel_dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
	var align_basis: Basis = Basis.looking_at(travel_dir, up_ref)

	var streak_len: float = clampf(0.35 + speed * (0.042 if is_boosting else 0.022), 0.35, 11.5)
	var thickness: float = 1.45 if is_boosting else 1.0
	var streak_basis: Basis = align_basis.scaled(Vector3(thickness, thickness, streak_len))

	if _dust_mat != null:
		_dust_mat.albedo_color.a = 0.62 if is_boosting else clampf(0.18 + speed * 0.0022, 0.18, 0.48)
		_dust_mat.emission_energy_multiplier = 2.8 if is_boosting else 1.5

	for i: int in range(DUST_COUNT):
		var p: Vector3 = _dust_positions[i]
		p.x = ship_pos.x - DUST_HALF_SIZE + fposmod(p.x - (ship_pos.x - DUST_HALF_SIZE), DUST_BOX_SIZE)
		p.y = ship_pos.y - DUST_HALF_SIZE + fposmod(p.y - (ship_pos.y - DUST_HALF_SIZE), DUST_BOX_SIZE)
		p.z = ship_pos.z - DUST_HALF_SIZE + fposmod(p.z - (ship_pos.z - DUST_HALF_SIZE), DUST_BOX_SIZE)
		_dust_positions[i] = p
		_dust_multimesh.set_instance_transform(i, Transform3D(streak_basis, p))
