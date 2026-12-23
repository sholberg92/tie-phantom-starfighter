class_name SpaceEnvironment
extends Node3D

const STAR_DESTROYER_POS: Vector3 = Vector3(-420.0, -90.0, -1080.0)
const STAR_DESTROYER_ROT_DEG: Vector3 = Vector3(5.0, 138.0, -4.0)
const STAR_DESTROYER_SCALE: float = 65.0

const DUST_COUNT: int = 260
const DUST_BOX_SIZE: float = 160.0
const DUST_HALF_SIZE: float = 80.0

const SUN_DIRECTION: Vector3 = Vector3(0.54, 0.36, -0.76)

const ASTEROID_ROCK_TEX_PATH: String = "res://assets/textures/asteroid_rock_albedo.jpg"
const GAS_GIANT_TEX_PATH: String = "res://assets/textures/gas_giant_albedo.jpg"
const NEBULA_CLOUD_TEX_PATH: String = "res://assets/textures/starwars_nebula_cloud.jpg"
const ASTEROID_ROCK_SHADER_PATH: String = "res://shaders/asteroid_rock.gdshader"
const NEBULA_BACKDROP_SHADER_PATH: String = "res://shaders/nebula_backdrop.gdshader"

class AsteroidRecord:
	var node: MeshInstance3D
	var angular_vel: Vector3

var _star_destroyer_root: Node3D
var _nebula_root: Node3D
var _asteroid_shader: Shader
var _asteroid_rock_tex: Texture2D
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
	_asteroid_shader = ResourceLoader.load(ASTEROID_ROCK_SHADER_PATH) as Shader
	_asteroid_rock_tex = _load_texture_robust(ASTEROID_ROCK_TEX_PATH)
	_setup_world_environment_and_lights()
	_setup_nebula_vista()
	_setup_star_destroyer()
	_setup_distant_planet_and_moon()
	_setup_asteroid_belt()
	_setup_training_pylons()
	_setup_space_dust()


func _load_texture_robust(res_path: String) -> Texture2D:
	if FileAccess.file_exists(res_path + ".import") or FileAccess.file_exists(res_path + ".remap"):
		var loaded: Texture2D = ResourceLoader.load(res_path) as Texture2D
		if loaded != null:
			return loaded
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return ResourceLoader.load(res_path) as Texture2D


func _setup_nebula_vista() -> void:
	_nebula_root = Node3D.new()
	_nebula_root.name = "DistantNebulaVista"
	add_child(_nebula_root)

	var nebula_shader: Shader = ResourceLoader.load(NEBULA_BACKDROP_SHADER_PATH) as Shader
	var nebula_tex: Texture2D = _load_texture_robust(NEBULA_CLOUD_TEX_PATH)
	if nebula_shader == null or nebula_tex == null:
		return

	var nebula_mat: ShaderMaterial = ShaderMaterial.new()
	nebula_mat.shader = nebula_shader
	nebula_mat.set_shader_parameter("nebula_tex", nebula_tex)
	nebula_mat.set_shader_parameter("intensity", 0.62)
	nebula_mat.set_shader_parameter("tint", Color(1.0, 1.0, 1.0))

	# Colossal curved spherical sky patch (110 deg wide x 62 deg tall -> matches 16:9 aspect)
	var patch_mesh: ArrayMesh = _create_spherical_patch_mesh(5200.0, 110.0, 62.0, 32, 20)
	var nebula_mi: MeshInstance3D = MeshInstance3D.new()
	nebula_mi.name = "StarWarsNebulaDome"
	nebula_mi.mesh = patch_mesh
	nebula_mi.material_override = nebula_mat
	# Frame ahead-left & upper-center behind the Star Destroyer and ringed gas giant
	nebula_mi.rotation_degrees = Vector3(11.0, 14.0, -8.0)
	nebula_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nebula_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	nebula_mi.extra_cull_margin = 16000.0
	nebula_mi.sorting_offset = -500.0
	_nebula_root.add_child(nebula_mi)


func _create_spherical_patch_mesh(
	radius: float,
	arc_width_deg: float,
	arc_height_deg: float,
	seg_x: int,
	seg_y: int
) -> ArrayMesh:
	var half_w: float = deg_to_rad(arc_width_deg * 0.5)
	var half_h: float = deg_to_rad(arc_height_deg * 0.5)

	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var idx: PackedInt32Array = PackedInt32Array()

	for iy: int in range(seg_y + 1):
		var v: float = float(iy) / float(seg_y)
		var el: float = lerpf(half_h, -half_h, v)
		var cos_el: float = cos(el)
		var sin_el: float = sin(el)
		for ix: int in range(seg_x + 1):
			var u: float = float(ix) / float(seg_x)
			var az: float = lerpf(-half_w, half_w, u)
			var pos: Vector3 = Vector3(
				radius * cos_el * sin(az),
				radius * sin_el,
				-radius * cos_el * cos(az)
			)
			verts.append(pos)
			norms.append(-pos.normalized())
			uvs.append(Vector2(u, v))

	var row_stride: int = seg_x + 1
	for iy: int in range(seg_y):
		for ix: int in range(seg_x):
			var a: int = iy * row_stride + ix
			var b: int = a + 1
			var c: int = (iy + 1) * row_stride + ix
			var d: int = c + 1

			idx.append(a)
			idx.append(b)
			idx.append(d)

			idx.append(a)
			idx.append(d)
			idx.append(c)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx

	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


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

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// True 3D Simplex Noise (Ashima / Gustavson) — zero cubic grid seams!
vec4 mod289_4(vec4 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec3 mod289_3(vec3 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec4 permute(vec4 x) { return mod289_4(((x * 34.0) + 1.0) * x); }
vec4 taylorInvSqrt(vec4 r) { return 1.79284291400159 - 0.85373472095314 * r; }

float snoise(vec3 v) {
	const vec2 C = vec2(1.0 / 6.0, 1.0 / 3.0);
	const vec4 D = vec4(0.0, 0.5, 1.0, 2.0);

	vec3 i  = floor(v + dot(v, C.yyy));
	vec3 x0 = v - i + dot(i, C.xxx);

	vec3 g = step(x0.yzx, x0.xyz);
	vec3 l = 1.0 - g;
	vec3 i1 = min(g.xyz, l.zxy);
	vec3 i2 = max(g.xyz, l.zxy);

	vec3 x1 = x0 - i1 + C.xxx;
	vec3 x2 = x0 - i2 + C.yyy;
	vec3 x3 = x0 - D.yyy;

	i = mod289_3(i);
	vec4 p = permute(permute(permute(
		i.z + vec4(0.0, i1.z, i2.z, 1.0))
		+ i.y + vec4(0.0, i1.y, i2.y, 1.0))
		+ i.x + vec4(0.0, i1.x, i2.x, 1.0));

	float n_ = 0.142857142857;
	vec3 ns = n_ * D.wyz - D.xzx;

	vec4 j = p - 49.0 * floor(p * ns.z * ns.z);
	vec4 x_ = floor(j * ns.z);
	vec4 y_ = floor(j - 7.0 * x_);

	vec4 x = x_ * ns.x + ns.yyyy;
	vec4 y = y_ * ns.x + ns.yyyy;
	vec4 h = 1.0 - abs(x) - abs(y);

	vec4 b0 = vec4(x.xy, y.xy);
	vec4 b1 = vec4(x.zw, y.zw);

	vec4 s0 = floor(b0) * 2.0 + 1.0;
	vec4 s1 = floor(b1) * 2.0 + 1.0;
	vec4 sh = -step(h, vec4(0.0));

	vec4 a0 = b0.xzyw + s0.xzyw * sh.xxyy;
	vec4 a1 = b1.xzyw + s1.xzyw * sh.zzww;

	vec3 p0 = vec3(a0.xy, h.x);
	vec3 p1 = vec3(a0.zw, h.y);
	vec3 p2 = vec3(a1.xy, h.z);
	vec3 p3 = vec3(a1.zw, h.w);

	vec4 norm = taylorInvSqrt(vec4(dot(p0, p0), dot(p1, p1), dot(p2, p2), dot(p3, p3)));
	p0 *= norm.x;
	p1 *= norm.y;
	p2 *= norm.z;
	p3 *= norm.w;

	vec4 m = max(0.6 - vec4(dot(x0, x0), dot(x1, x1), dot(x2, x2), dot(x3, x3)), 0.0);
	m = m * m;
	return 42.0 * dot(m * m, vec4(dot(p0, x0), dot(p1, x1), dot(p2, x2), dot(p3, x3)));
}

// Orthonormal 3D rotation between octaves eliminates any directional artifacts
const mat3 OCT_ROT = mat3(
	vec3(0.00,  0.80,  0.60),
	vec3(-0.80,  0.36, -0.48),
	vec3(-0.60, -0.48,  0.64)
);

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * (snoise(p) * 0.5 + 0.5);
		p = OCT_ROT * p * 2.07 + vec3(7.3, -4.1, 3.7);
		a *= 0.5;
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
	vec3 offset = (rnd - 0.5) * 0.52;
	float d = length(local - offset);
	float core = exp(-d * d * size_sharpness);
	float twinkle = 0.90 + 0.10 * sin(TIME * (1.2 + rnd.y * 2.5) + rnd.z * 62.83);

	vec3 tint = mix(vec3(0.72, 0.86, 1.0), vec3(1.0, 0.97, 0.90), rnd.y);
	tint = mix(tint, vec3(1.0, 0.78, 0.54), smoothstep(0.74, 1.0, rnd.z));
	float mag = pow((rnd.x - threshold) / (1.0 - threshold), 1.5);
	return tint * core * brightness * (0.40 + 1.35 * mag) * twinkle;
}

void sky() {
	vec3 dir = normalize(EYEDIR);

	// Deep outer-rim void base
	vec3 col = vec3(0.004, 0.006, 0.014);

	// Organic domain-warped galactic dust & nebula clouds (100% seamless in 3D)
	vec3 warp = vec3(
		fbm(dir * 2.1 + vec3(1.7, -2.3, 0.9)),
		fbm(dir * 2.1 + vec3(-3.1, 1.4, 2.8)),
		fbm(dir * 2.1 + vec3(2.4, 2.9, -1.6))
	) - 0.5;

	vec3 band_normal = normalize(vec3(0.28, 0.84, 0.46));
	float band_dist = abs(dot(normalize(dir + warp * 0.28), band_normal));
	float band_mask = exp(-band_dist * band_dist * 5.2);

	float n1 = fbm(dir * 2.4 + warp * 1.15);
	float n2 = fbm(dir * 4.8 - warp * 1.35 + vec3(4.2, -1.9, 2.7));
	float dark_rift = smoothstep(0.46, 0.76, fbm(dir * 5.6 + warp * 1.6 + vec3(-2.5, 3.1, -1.4)));

	vec3 indigo_neb = vec3(0.032, 0.052, 0.135) * smoothstep(0.32, 0.82, n1);
	vec3 teal_neb = vec3(0.016, 0.078, 0.110) * smoothstep(0.46, 0.86, n2);
	vec3 amber_neb = vec3(0.110, 0.052, 0.022) * smoothstep(0.56, 0.90, n1 * n2 * 1.45);

	col += (indigo_neb + teal_neb * 0.72 + amber_neb * 0.58) * band_mask * (1.0 - 0.58 * dark_rift);
	col += indigo_neb * 0.16;

	// Multi-layered crisp seamless 3D starfield
	col += star_layer(dir, 140.0, 0.958, 66.0, 2.1);
	col += star_layer(dir, 270.0, 0.938, 78.0, 1.2);
	col += star_layer(dir, 480.0, 0.912, 92.0, 0.6);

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
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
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

	var ion_shader: Shader = ResourceLoader.load("res://shaders/ion_thruster.gdshader") as Shader
	var plume_mat: Material
	if ion_shader != null:
		var smat: ShaderMaterial = ShaderMaterial.new()
		smat.shader = ion_shader
		smat.set_shader_parameter("core_color", Vector3(2.2, 3.2, 4.0))
		smat.set_shader_parameter("mid_color", Vector3(0.28, 1.35, 2.8))
		smat.set_shader_parameter("outer_color", Vector3(0.06, 0.45, 1.35))
		smat.set_shader_parameter("boost_color", Vector3(0.65, 1.85, 3.2))
		smat.set_shader_parameter("throttle_drive", 1.05)
		smat.set_shader_parameter("boost_amount", 0.25)
		smat.set_shader_parameter("cloak_fade", 1.0)
		smat.set_shader_parameter("time_scale", 8.5)
		smat.set_shader_parameter("diamond_count", 3.5)
		plume_mat = smat
	else:
		var fallback_mat: StandardMaterial3D = StandardMaterial3D.new()
		fallback_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fallback_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fallback_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		fallback_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		fallback_mat.albedo_color = Color(0.22, 0.74, 1.0, 0.34)
		plume_mat = fallback_mat

	var plume_mi: MeshInstance3D = MeshInstance3D.new()
	plume_mi.mesh = plume_mesh
	plume_mi.material_override = plume_mat
	plume_mi.position = local_pos + Vector3(0.0, 0.0, plume_len * 0.5)
	plume_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	plume_mi.scale = Vector3(core_radius * 1.15, plume_len, core_radius * 1.15)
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

	var planet_radius: float = 400.0
	var gas_giant_tex: Texture2D = _load_texture_robust(GAS_GIANT_TEX_PATH)

	# Nano Banana equirectangular gas giant with seamless wrap drift, gibbous phase lighting & Rayleigh limb
	var planet_shader: Shader = Shader.new()
	planet_shader.code = """
shader_type spatial;
render_mode cull_back, unshaded;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 sun_dir = vec3(0.62, 0.48, 0.62);
uniform float drift_speed = 0.0018;

varying vec3 world_norm;

void vertex() {
	world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 wn = normalize(world_norm);
	vec3 vn = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	vec3 s_dir = normalize(sun_dir);

	// Slow gentle atmospheric drift with C1-continuous horizontal seam crossfade
	float u_scroll = fract(UV.x + TIME * drift_speed);
	float blend_w = 0.06;
	float u_main = u_scroll * (1.0 - blend_w);
	float u_seam = clamp(u_main + (1.0 - blend_w), 0.0, 1.0);
	float seam_blend = 1.0 - smoothstep(0.0, blend_w, u_scroll);

	vec3 tex_main = texture(albedo_tex, vec2(u_main, UV.y)).rgb;
	vec3 tex_seam = texture(albedo_tex, vec2(u_seam, UV.y)).rgb;
	vec3 surf = mix(tex_main, tex_seam, seam_blend);

	// Cinematic 3/4 gibbous sun phase so the painted cloud bands & storm vortices read crisply
	float ndotl = dot(wn, s_dir);
	float diffuse = smoothstep(-0.22, 0.72, ndotl);
	float sun_limb = smoothstep(-0.15, 0.40, ndotl);
	float terminator = smoothstep(-0.20, 0.06, ndotl) * (1.0 - smoothstep(0.06, 0.40, ndotl));

	vec3 night_tint = surf * vec3(0.05, 0.08, 0.17);
	vec3 lit_surf = mix(night_tint, surf * 0.96, diffuse);

	// Soft Rayleigh blue/cyan atmospheric limb scattering strongest on sunlit horizon
	float ndotv = clamp(dot(vn, v), 0.0, 1.0);
	float one_minus_ndotv = max(1.0 - ndotv, 0.0001);
	float fresnel_tight = pow(one_minus_ndotv, 3.0);
	float fresnel_wide = pow(one_minus_ndotv, 1.75);
	vec3 rayleigh_col = mix(vec3(0.18, 0.48, 0.88), vec3(0.42, 0.76, 1.0), fresnel_tight);
	vec3 term_amber = vec3(0.84, 0.42, 0.18) * terminator * fresnel_wide * 0.24;
	vec3 night_rim = vec3(0.02, 0.04, 0.09) * fresnel_tight * (1.0 - sun_limb);

	vec3 atmo = (rayleigh_col * (fresnel_tight * 0.58 + fresnel_wide * 0.12) + term_amber) * sun_limb + night_rim;
	ALBEDO = lit_surf + atmo;
}
"""
	var planet_mat: ShaderMaterial = ShaderMaterial.new()
	planet_mat.shader = planet_shader
	planet_mat.set_shader_parameter("sun_dir", Vector3(0.62, 0.48, 0.62).normalized())
	if gas_giant_tex != null:
		planet_mat.set_shader_parameter("albedo_tex", gas_giant_tex)

	var planet_mesh: SphereMesh = SphereMesh.new()
	planet_mesh.radius = planet_radius
	planet_mesh.height = planet_radius * 2.0
	planet_mesh.radial_segments = 64
	planet_mesh.rings = 48

	var planet_mi: MeshInstance3D = MeshInstance3D.new()
	planet_mi.name = "GasGiantSphere"
	planet_mi.mesh = planet_mesh
	planet_mi.material_override = planet_mat
	planet_mi.rotation_degrees = Vector3(14.0, -25.0, 16.0)
	planet_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet_root.add_child(planet_mi)

	# Planetary ring annulus (96 segments) with crisp icy/dusty ringlets, Cassini division, & planet shadow
	var ring_mesh: ArrayMesh = _create_ring_mesh(505.0, 920.0, 96)
	var ring_shader: Shader = Shader.new()
	ring_shader.code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_never, unshaded;

uniform vec3 planet_center = vec3(1650.0, 520.0, -2100.0);
uniform float planet_radius = 400.0;
uniform vec3 sun_dir = vec3(0.54, 0.36, -0.76);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = clamp(UV.y, 0.0, 1.0);

	// Multi-frequency icy & dusty ringlets
	float macro_band = 0.55 + 0.45 * sin(r * 28.0 + 0.6);
	float fine_ringlets = 0.5 + 0.5 * sin(r * 135.0) * cos(r * 61.0 + 1.1);
	float micro_dust = 0.5 + 0.5 * sin(r * 290.0);
	float density = clamp(macro_band * 0.58 + fine_ringlets * 0.30 + micro_dust * 0.12, 0.0, 1.0);

	// Iconic Cassini division & delicate outer Encke gap
	float cassini = 1.0 - smoothstep(0.55, 0.585, r) * (1.0 - smoothstep(0.625, 0.66, r)) * 0.94;
	float encke = 1.0 - smoothstep(0.825, 0.836, r) * (1.0 - smoothstep(0.844, 0.856, r)) * 0.82;
	float inner_c_ring = mix(0.32, 1.0, smoothstep(0.06, 0.24, r));
	float edge = smoothstep(0.0, 0.06, r) * (1.0 - smoothstep(0.90, 1.0, r));

	// Analytical planet-sphere shadow cast cleanly across the rings opposite sun_dir
	vec3 rel = world_pos - planet_center;
	vec3 s_dir = normalize(sun_dir);
	float proj = dot(rel, s_dir);
	float d_axis = length(rel - s_dir * proj);
	float behind_planet = step(proj, 0.0);
	float lit_cyl = smoothstep(planet_radius * 0.96, planet_radius * 1.045, d_axis);
	float planet_shadow = mix(1.0, lit_cyl, behind_planet);

	// Warm dusty amber-ochre inner bands transitioning to cool icy pearl outer ringlets
	vec3 dusty_col = vec3(0.46, 0.39, 0.32);
	vec3 cream_col = vec3(0.76, 0.70, 0.60);
	vec3 icy_col = vec3(0.78, 0.84, 0.90);
	vec3 base_col = mix(dusty_col, cream_col, density);
	base_col = mix(base_col, icy_col, smoothstep(0.42, 0.88, r) * 0.42 * fine_ringlets);

	vec3 shadowed_col = mix(vec3(0.025, 0.038, 0.075), base_col * 0.92, planet_shadow);
	ALBEDO = shadowed_col;
	ALPHA = clamp(edge * inner_c_ring * cassini * encke * (0.24 + 0.58 * density), 0.0, 0.88);
}
"""
	var ring_mat: ShaderMaterial = ShaderMaterial.new()
	ring_mat.shader = ring_shader
	ring_mat.set_shader_parameter("planet_center", planet_root.position)
	ring_mat.set_shader_parameter("planet_radius", planet_radius)
	ring_mat.set_shader_parameter("sun_dir", SUN_DIRECTION.normalized())

	var ring_mi: MeshInstance3D = MeshInstance3D.new()
	ring_mi.name = "PlanetaryRings"
	ring_mi.mesh = ring_mesh
	ring_mi.material_override = ring_mat
	ring_mi.rotation_degrees = Vector3(24.0, -14.0, 18.0)
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet_root.add_child(ring_mi)

	# Companion cratered rocky moon using smooth lunar-slate rock material (zero distant specular aliasing)
	var moon_mesh: ArrayMesh = _create_lunar_moon_mesh(107, 1.0)
	var moon_mat: Material = _create_asteroid_material(Color(0.88, 0.90, 0.95), 1.15, 0.06, 0.0, 0.02)

	var moon_mi: MeshInstance3D = MeshInstance3D.new()
	moon_mi.name = "CompanionRockyMoon"
	moon_mi.mesh = moon_mesh
	moon_mi.material_override = moon_mat
	moon_mi.position = Vector3(-480.0, 145.0, 340.0)
	moon_mi.scale = Vector3.ONE * 74.0
	moon_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet_root.add_child(moon_mi)


func _create_asteroid_material(
	tint: Color,
	triplanar_scale: float,
	bump_strength: float,
	min_metallic: float = 0.06,
	max_metallic: float = 0.28
) -> Material:
	if _asteroid_shader != null and _asteroid_rock_tex != null:
		var smat: ShaderMaterial = ShaderMaterial.new()
		smat.shader = _asteroid_shader
		smat.set_shader_parameter("rock_tex", _asteroid_rock_tex)
		smat.set_shader_parameter("tint_color", tint)
		smat.set_shader_parameter("triplanar_scale", triplanar_scale)
		smat.set_shader_parameter("bump_strength", bump_strength)
		smat.set_shader_parameter("min_metallic", min_metallic)
		smat.set_shader_parameter("max_metallic", max_metallic)
		return smat

	var fallback: StandardMaterial3D = StandardMaterial3D.new()
	fallback.albedo_color = Color(0.24, 0.23, 0.22) * tint
	fallback.roughness = 0.92
	fallback.metallic = 0.10
	return fallback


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

	# 6 distinct sculpted cratered asteroid variants (~1,700 smooth-shaded triangles each)
	var variants: Array[ArrayMesh] = [
		_create_detailed_asteroid_mesh(11, 1.0),
		_create_detailed_asteroid_mesh(23, 1.0),
		_create_detailed_asteroid_mesh(37, 1.0),
		_create_detailed_asteroid_mesh(53, 1.0),
		_create_detailed_asteroid_mesh(71, 1.0),
		_create_detailed_asteroid_mesh(89, 1.0),
	]

	var rock_tints: Array[Color] = [
		Color(0.86, 0.84, 0.81),  # Dark carbonaceous basalt
		Color(0.76, 0.80, 0.87),  # Cold iron-nickel slate
		Color(0.92, 0.84, 0.75),  # Warm silicate ochre-grey
		Color(0.70, 0.69, 0.72),  # Deep volcanic charcoal
	]

	var hero_mats: Array[Material] = []
	var mid_mats: Array[Material] = []
	var small_mats: Array[Material] = []
	for rc: Color in rock_tints:
		hero_mats.append(_create_asteroid_material(rc, 2.2, 0.48))
		mid_mats.append(_create_asteroid_material(rc, 1.15, 0.44))
		small_mats.append(_create_asteroid_material(rc, 0.68, 0.38))

	var placed_centers: Array[Vector3] = []
	var placed_radii: Array[float] = []

	# 4 Dramatic Hero Mega-Asteroids (radius 38..62m) flanking mid-distance left, right, below
	var hero_positions: Array[Vector3] = [
		Vector3(-235.0, -34.0, -295.0),
		Vector3(268.0, 26.0, -342.0),
		Vector3(42.0, -188.0, -412.0),
		Vector3(-342.0, 148.0, -562.0),
	]
	var hero_radii: Array[float] = [54.0, 58.0, 48.0, 44.0]
	var hero_variants: Array[int] = [0, 2, 4, 1]
	var hero_mat_indices: Array[int] = [0, 2, 1, 3]

	for h_idx: int in range(hero_positions.size()):
		var h_pos: Vector3 = hero_positions[h_idx]
		var h_rad: float = hero_radii[h_idx]
		_spawn_asteroid(
			belt_root,
			variants[hero_variants[h_idx] % variants.size()],
			hero_mats[hero_mat_indices[h_idx] % hero_mats.size()],
			h_pos,
			h_rad,
			0.028
		)
		placed_centers.append(h_pos)
		placed_radii.append(h_rad)

	# 30 Mid-sized craggy asteroids (10..28m) + 14 smaller tumbling space boulders (4..9m) = 48 total
	var scatter_idx: int = 0
	scatter_idx = _scatter_asteroid_tier(
		belt_root, variants, mid_mats, 30, 10.0, 28.0, 0.14,
		placed_centers, placed_radii, scatter_idx
	)
	_scatter_asteroid_tier(
		belt_root, variants, small_mats, 14, 4.0, 9.0, 0.24,
		placed_centers, placed_radii, scatter_idx
	)


func _scatter_asteroid_tier(
	belt_root: Node3D,
	variants: Array[ArrayMesh],
	mats: Array[Material],
	target_count: int,
	min_r: float,
	max_r: float,
	max_spin: float,
	placed_centers: Array[Vector3],
	placed_radii: Array[float],
	start_idx: int
) -> int:
	var scatter_idx: int = start_idx
	var placed: int = 0
	var attempts: int = 0
	while placed < target_count and attempts < 900:
		attempts += 1
		var base_r: float = _rng.randf_range(min_r, max_r)
		var side: float = -1.0 if ((scatter_idx + attempts) % 2 == 0) else 1.0
		var pos: Vector3 = Vector3(
			side * _rng.randf_range(120.0, 560.0) + _rng.randf_range(-45.0, 45.0),
			_rng.randf_range(-190.0, 185.0),
			_rng.randf_range(-780.0, 140.0)
		)

		# Guarantee clear player launch corridor (0,0,0) -> (0,0,-220) within 105m + boulder radius
		var closest_z: float = clampf(pos.z, -220.0, 0.0)
		var dist_to_corridor: float = pos.distance_to(Vector3(0.0, 0.0, closest_z))
		if dist_to_corridor < 105.0 + base_r:
			continue

		# Keep 240m + boulder radius clear of the Star Destroyer hull
		if pos.distance_to(STAR_DESTROYER_POS) < 240.0 + base_r:
			continue

		# Avoid overlapping previously placed asteroids
		var overlaps: bool = false
		for j: int in range(placed_centers.size()):
			var min_sep: float = (base_r + placed_radii[j]) * 1.45 + 14.0
			if pos.distance_squared_to(placed_centers[j]) < min_sep * min_sep:
				overlaps = true
				break
		if overlaps:
			continue

		_spawn_asteroid(
			belt_root,
			variants[scatter_idx % variants.size()],
			mats[scatter_idx % mats.size()],
			pos,
			base_r,
			max_spin
		)
		placed_centers.append(pos)
		placed_radii.append(base_r)
		placed += 1
		scatter_idx += 1
	return scatter_idx


func _spawn_asteroid(
	parent: Node3D,
	mesh: ArrayMesh,
	mat: Material,
	pos: Vector3,
	base_radius: float,
	max_spin: float
) -> void:
	var rock_mi: MeshInstance3D = MeshInstance3D.new()
	rock_mi.mesh = mesh
	rock_mi.material_override = mat
	rock_mi.position = pos
	rock_mi.scale = Vector3(
		base_radius * _rng.randf_range(0.84, 1.22),
		base_radius * _rng.randf_range(0.76, 1.16),
		base_radius * _rng.randf_range(0.84, 1.22)
	)
	rock_mi.rotation = Vector3(
		_rng.randf_range(0.0, TAU),
		_rng.randf_range(0.0, TAU),
		_rng.randf_range(0.0, TAU)
	)
	parent.add_child(rock_mi)

	var rec: AsteroidRecord = AsteroidRecord.new()
	rec.node = rock_mi
	rec.angular_vel = Vector3(
		_rng.randf_range(-max_spin, max_spin),
		_rng.randf_range(-max_spin * 1.15, max_spin * 1.15),
		_rng.randf_range(-max_spin * 0.85, max_spin * 0.85)
	)
	_asteroids.append(rec)


func _create_detailed_asteroid_mesh(seed_val: int, radius: float) -> ArrayMesh:
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = seed_val

	var base_sphere: SphereMesh = SphereMesh.new()
	base_sphere.radius = radius
	base_sphere.height = radius * 2.0
	base_sphere.radial_segments = 36
	base_sphere.rings = 24

	var src_arrays: Array = base_sphere.get_mesh_arrays()
	var src_verts: PackedVector3Array = src_arrays[Mesh.ARRAY_VERTEX]
	var src_indices: PackedInt32Array = src_arrays[Mesh.ARRAY_INDEX]

	# Macro asymmetric potato/boulder ellipsoid stretch
	var stretch: Vector3 = Vector3(
		local_rng.randf_range(0.78, 1.28),
		local_rng.randf_range(0.70, 1.14),
		local_rng.randf_range(0.80, 1.30)
	)
	var avg_stretch: float = (stretch.x + stretch.y + stretch.z) / 3.0
	stretch /= avg_stretch

	# 4 harmonic ellipsoid lobes for organic craggy boulder silhouettes
	var lobe_dirs: Array[Vector3] = []
	var lobe_freqs: Array[float] = []
	var lobe_amps: Array[float] = []
	var lobe_phases: Array[float] = []
	for _l: int in range(4):
		var ld: Vector3 = Vector3(
			local_rng.randf_range(-1.0, 1.0),
			local_rng.randf_range(-1.0, 1.0),
			local_rng.randf_range(-1.0, 1.0)
		).normalized()
		lobe_dirs.append(ld)
		lobe_freqs.append(local_rng.randf_range(1.9, 3.6))
		lobe_amps.append(local_rng.randf_range(0.06, 0.13))
		lobe_phases.append(local_rng.randf_range(0.0, TAU))

	# Multi-octave seamless 3D Simplex FBM + Ridged rock fracture noise
	var macro_noise: FastNoiseLite = FastNoiseLite.new()
	macro_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	macro_noise.seed = seed_val * 97 + 13
	macro_noise.frequency = 0.90
	macro_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	macro_noise.fractal_octaves = 3
	macro_noise.fractal_gain = 0.50

	var ridge_noise: FastNoiseLite = FastNoiseLite.new()
	ridge_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridge_noise.seed = seed_val * 193 + 47
	ridge_noise.frequency = 1.75
	ridge_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridge_noise.fractal_octaves = 3
	ridge_noise.fractal_gain = 0.52

	# 7..10 true 3D bowl-shaped impact craters with raised ejecta rim lips
	var crater_count: int = local_rng.randi_range(7, 10)
	var crater_dirs: Array[Vector3] = []
	var crater_rads: Array[float] = []
	var crater_depths: Array[float] = []
	var crater_rims: Array[float] = []

	for _c: int in range(crater_count):
		var c_dir: Vector3 = Vector3(
			local_rng.randf_range(-1.0, 1.0),
			local_rng.randf_range(-1.0, 1.0),
			local_rng.randf_range(-1.0, 1.0)
		).normalized()
		var c_rad: float = local_rng.randf_range(0.18, 0.46)
		var c_depth: float = clampf(c_rad * local_rng.randf_range(0.30, 0.46), 0.055, 0.19)
		var c_rim: float = c_depth * local_rng.randf_range(0.24, 0.38)
		crater_dirs.append(c_dir)
		crater_rads.append(c_rad)
		crater_depths.append(c_depth)
		crater_rims.append(c_rim)

	var disp_verts: PackedVector3Array = PackedVector3Array()
	disp_verts.resize(src_verts.size())
	var vert_colors: PackedColorArray = PackedColorArray()
	vert_colors.resize(src_verts.size())

	for i: int in range(src_verts.size()):
		var n: Vector3 = src_verts[i].normalized()

		var lobe_disp: float = 0.0
		for l_idx: int in range(4):
			lobe_disp += sin(n.dot(lobe_dirs[l_idx]) * lobe_freqs[l_idx] + lobe_phases[l_idx]) * lobe_amps[l_idx]

		var fbm_val: float = macro_noise.get_noise_3dv(n) * 0.16
		var ridge_val: float = (ridge_noise.get_noise_3dv(n) - 0.35) * 0.11

		var crater_disp: float = 0.0
		var cavity_ao: float = 1.0 - clampf(-fbm_val * 0.85, 0.0, 0.16)
		var ridge_wear: float = clampf((ridge_val + 0.04) * 4.5, 0.0, 0.60)

		for c_idx: int in range(crater_count):
			var ang: float = acos(clampf(n.dot(crater_dirs[c_idx]), -1.0, 1.0))
			var c_rad: float = crater_rads[c_idx]
			var t: float = ang / c_rad
			if t < 1.65:
				var c_depth: float = crater_depths[c_idx]
				var c_rim: float = crater_rims[c_idx]
				if t < 1.0:
					var bowl_factor: float = pow(maxf(1.0 - t * t, 0.0), 1.25)
					crater_disp -= c_depth * bowl_factor
					cavity_ao -= bowl_factor * clampf(c_depth * 2.35, 0.12, 0.38)
				var rim_bell: float = exp(-pow((t - 0.98) / 0.20, 2.0))
				crater_disp += c_rim * rim_bell
				ridge_wear = maxf(ridge_wear, rim_bell * 0.78)

		var radial_scale: float = clampf(1.0 + lobe_disp + fbm_val + ridge_val + crater_disp, 0.54, 1.46)
		var sculpted: Vector3 = n * (radius * radial_scale)
		disp_verts[i] = Vector3(sculpted.x * stretch.x, sculpted.y * stretch.y, sculpted.z * stretch.z)
		vert_colors[i] = Color(clampf(cavity_ao, 0.55, 1.0), clampf(ridge_wear, 0.0, 1.0), 0.0, 1.0)

	return _build_smooth_welded_mesh(disp_verts, vert_colors, src_indices)


func _create_lunar_moon_mesh(seed_val: int, radius: float) -> ArrayMesh:
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = seed_val

	var base_sphere: SphereMesh = SphereMesh.new()
	base_sphere.radius = radius
	base_sphere.height = radius * 2.0
	base_sphere.radial_segments = 36
	base_sphere.rings = 24

	var src_arrays: Array = base_sphere.get_mesh_arrays()
	var src_verts: PackedVector3Array = src_arrays[Mesh.ARRAY_VERTEX]
	var src_indices: PackedInt32Array = src_arrays[Mesh.ARRAY_INDEX]

	var crater_count: int = 12
	var crater_dirs: Array[Vector3] = []
	var crater_rads: Array[float] = []
	var crater_depths: Array[float] = []
	for _c: int in range(crater_count):
		crater_dirs.append(Vector3(
			local_rng.randf_range(-1.0, 1.0),
			local_rng.randf_range(-1.0, 1.0),
			local_rng.randf_range(-1.0, 1.0)
		).normalized())
		var cr: float = local_rng.randf_range(0.14, 0.34)
		crater_rads.append(cr)
		crater_depths.append(cr * local_rng.randf_range(0.11, 0.18))

	var disp_verts: PackedVector3Array = PackedVector3Array()
	disp_verts.resize(src_verts.size())
	var vert_colors: PackedColorArray = PackedColorArray()
	vert_colors.resize(src_verts.size())

	for i: int in range(src_verts.size()):
		var n: Vector3 = src_verts[i].normalized()
		var disp: float = 0.0
		var cavity_ao: float = 1.0
		var ridge_wear: float = 0.0
		for c_idx: int in range(crater_count):
			var ang: float = acos(clampf(n.dot(crater_dirs[c_idx]), -1.0, 1.0))
			var t: float = ang / crater_rads[c_idx]
			if t < 1.6:
				var cd: float = crater_depths[c_idx]
				if t < 1.0:
					var bowl: float = pow(maxf(1.0 - t * t, 0.0), 1.25)
					disp -= cd * bowl
					cavity_ao -= bowl * 0.28
				var rim: float = exp(-pow((t - 0.98) / 0.19, 2.0))
				disp += cd * 0.32 * rim
				ridge_wear = maxf(ridge_wear, rim * 0.55)
		disp_verts[i] = n * (radius * (1.0 + disp))
		vert_colors[i] = Color(clampf(cavity_ao, 0.58, 1.0), clampf(ridge_wear, 0.0, 1.0), 0.0, 1.0)

	return _build_smooth_welded_mesh(disp_verts, vert_colors, src_indices)


func _build_smooth_welded_mesh(
	verts: PackedVector3Array,
	colors: PackedColorArray,
	indices: PackedInt32Array
) -> ArrayMesh:
	# Weld shared seam & pole vertices by quantized position so smooth normals are 100% seamless
	var key_to_weld: Dictionary = {}
	var vert_to_weld: PackedInt32Array = PackedInt32Array()
	vert_to_weld.resize(verts.size())
	var weld_normals: Array[Vector3] = []

	for i: int in range(verts.size()):
		var v: Vector3 = verts[i]
		var key: Vector3i = Vector3i(roundi(v.x * 5000.0), roundi(v.y * 5000.0), roundi(v.z * 5000.0))
		if key_to_weld.has(key):
			vert_to_weld[i] = int(key_to_weld[key])
		else:
			var w_id: int = weld_normals.size()
			key_to_weld[key] = w_id
			vert_to_weld[i] = w_id
			weld_normals.append(Vector3.ZERO)

	# Accumulate area-weighted smooth face normals (Godot CW outward normal = (c - a) x (b - a))
	for t: int in range(0, indices.size(), 3):
		var ia: int = indices[t]
		var ib: int = indices[t + 1]
		var ic: int = indices[t + 2]
		var a: Vector3 = verts[ia]
		var b: Vector3 = verts[ib]
		var c: Vector3 = verts[ic]
		var area_normal: Vector3 = (c - a).cross(b - a)
		if area_normal.length_squared() < 0.000000001:
			continue
		var wa: int = vert_to_weld[ia]
		var wb: int = vert_to_weld[ib]
		var wc: int = vert_to_weld[ic]
		weld_normals[wa] += area_normal
		weld_normals[wb] += area_normal
		weld_normals[wc] += area_normal

	var smooth_norms: PackedVector3Array = PackedVector3Array()
	smooth_norms.resize(verts.size())
	for i: int in range(verts.size()):
		var wn: Vector3 = weld_normals[vert_to_weld[i]]
		smooth_norms[i] = wn.normalized() if wn.length_squared() > 0.0000001 else verts[i].normalized()

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = smooth_norms
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices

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

	# Keep distant nebula dome anchored at ship_pos so it stays infinitely far like a skybox
	if _nebula_root != null:
		_nebula_root.global_position = ship_pos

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
