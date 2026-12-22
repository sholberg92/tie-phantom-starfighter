class_name LaserSystem
extends Node3D

const BOLT_SPEED: float = 680.0
const BOLT_LIFETIME: float = 2.2
const LASER_SHADER_PATH: String = "res://shaders/laser_bolt.gdshader"

const ALT_PATTERN: Array = [
	[1, 2],
	[0],
	[3, 4],
]

class BoltInstance:
	var root: Node3D
	var pos: Vector3
	var vel: Vector3
	var age: float = 0.0
	var damage: float = 30.0

class MuzzleFlashInstance:
	var root: Node3D
	var light: OmniLight3D
	var age: float = 0.0
	var duration: float = 0.085
	var base_scale: float = 1.0

class DebrisPiece:
	var mesh: MeshInstance3D
	var vel: Vector3
	var rot_vel: Vector3
	var base_scale: Vector3

class ExplosionInstance:
	var root: Node3D
	var light: OmniLight3D
	var core_mesh: MeshInstance3D
	var outer_mesh: MeshInstance3D
	var ring_mesh: MeshInstance3D
	var core_mat: StandardMaterial3D
	var outer_mat: StandardMaterial3D
	var ring_mat: StandardMaterial3D
	var debris: Array[DebrisPiece] = []
	var age: float = 0.0
	var duration: float = 0.9
	var scale_factor: float = 1.0
	var is_shield: bool = false

var _bolts: Array[BoltInstance] = []
var _muzzle_flashes: Array[MuzzleFlashInstance] = []
var _explosions: Array[ExplosionInstance] = []

var _cooldown: float = 0.0
var _alt_step: int = 0

var _laser_shader: Shader
var _core_mesh: ArrayMesh
var _mantle_mesh: ArrayMesh
var _halo_mesh: ArrayMesh
var _core_mat: ShaderMaterial
var _mantle_mat: ShaderMaterial
var _halo_mat: ShaderMaterial

var _flash_sphere_mesh: SphereMesh
var _flash_quad_mesh: QuadMesh
var _flash_core_mat: StandardMaterial3D
var _flash_flare_mat: StandardMaterial3D

var _exp_sphere_mesh: SphereMesh
var _exp_ring_mesh: TorusMesh
var _debris_mesh: BoxMesh

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_build_shared_resources()


func _build_shared_resources() -> void:
	_laser_shader = ResourceLoader.load(LASER_SHADER_PATH) as Shader

	# 1. Inner Blinding Pure-White Core Teardrop (~0.45x radius, ~0.78x length)
	_core_mesh = _create_teardrop_mesh(0.11, -0.90, -0.40, 14.20, 16, 8, 16)
	# 2. Outer Imperial Emerald-Green Plasma Mantle Teardrop (~19.5m elongated teardrop)
	_mantle_mesh = _create_teardrop_mesh(0.25, -1.05, -0.40, 18.60, 16, 9, 20)
	# 3. Subtle Outer Soft Green Aura Halo (~1.8x radius)
	_halo_mesh = _create_teardrop_mesh(0.45, -1.20, -0.40, 19.60, 16, 8, 16)

	_core_mat = ShaderMaterial.new()
	_core_mat.shader = _laser_shader
	_core_mat.set_shader_parameter("head_color", Vector3(4.2, 4.6, 4.3))
	_core_mat.set_shader_parameter("tail_color", Vector3(2.6, 3.8, 2.9))
	_core_mat.set_shader_parameter("intensity", 1.05)
	_core_mat.set_shader_parameter("base_alpha", 1.0)
	_core_mat.set_shader_parameter("edge_power", 0.45)
	_core_mat.set_shader_parameter("min_radial", 0.80)
	_core_mat.set_shader_parameter("tail_fade_start", 0.22)
	_core_mat.set_shader_parameter("tail_fade_power", 1.15)
	_core_mat.set_shader_parameter("shimmer_amount", 0.04)
	_core_mat.set_shader_parameter("core_boost", 0.45)

	_mantle_mat = ShaderMaterial.new()
	_mantle_mat.shader = _laser_shader
	_mantle_mat.set_shader_parameter("head_color", Vector3(0.10, 3.2, 0.32))
	_mantle_mat.set_shader_parameter("tail_color", Vector3(0.02, 1.6, 0.14))
	_mantle_mat.set_shader_parameter("intensity", 1.05)
	_mantle_mat.set_shader_parameter("base_alpha", 0.94)
	_mantle_mat.set_shader_parameter("edge_power", 0.72)
	_mantle_mat.set_shader_parameter("min_radial", 0.42)
	_mantle_mat.set_shader_parameter("tail_fade_start", 0.25)
	_mantle_mat.set_shader_parameter("tail_fade_power", 1.05)
	_mantle_mat.set_shader_parameter("shimmer_amount", 0.05)
	_mantle_mat.set_shader_parameter("core_boost", 0.30)

	_halo_mat = ShaderMaterial.new()
	_halo_mat.shader = _laser_shader
	_halo_mat.set_shader_parameter("head_color", Vector3(0.04, 1.6, 0.16))
	_halo_mat.set_shader_parameter("tail_color", Vector3(0.01, 0.75, 0.06))
	_halo_mat.set_shader_parameter("intensity", 0.90)
	_halo_mat.set_shader_parameter("base_alpha", 0.24)
	_halo_mat.set_shader_parameter("min_radial", 0.20)
	_halo_mat.set_shader_parameter("edge_power", 1.55)
	_halo_mat.set_shader_parameter("tail_fade_start", 0.10)
	_halo_mat.set_shader_parameter("tail_fade_power", 1.65)
	_halo_mat.set_shader_parameter("shimmer_amount", 0.05)
	_halo_mat.set_shader_parameter("core_boost", 0.15)

	# Muzzle flash shared geometry & additive glowing materials
	_flash_sphere_mesh = SphereMesh.new()
	_flash_sphere_mesh.radius = 0.55
	_flash_sphere_mesh.height = 1.1
	_flash_sphere_mesh.radial_segments = 12
	_flash_sphere_mesh.rings = 8

	_flash_quad_mesh = QuadMesh.new()
	_flash_quad_mesh.size = Vector2(2.6, 0.28)

	_flash_core_mat = StandardMaterial3D.new()
	_flash_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_flash_core_mat.albedo_color = Color(0.85, 1.0, 0.88, 0.95)
	_flash_core_mat.emission_enabled = true
	_flash_core_mat.emission = Color(0.75, 1.0, 0.80)
	_flash_core_mat.emission_energy_multiplier = 6.0

	_flash_flare_mat = StandardMaterial3D.new()
	_flash_flare_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_flare_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_flare_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_flare_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_flash_flare_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flash_flare_mat.albedo_color = Color(0.25, 1.0, 0.35, 0.85)
	_flash_flare_mat.emission_enabled = true
	_flash_flare_mat.emission = Color(0.18, 1.0, 0.32)
	_flash_flare_mat.emission_energy_multiplier = 4.5

	# Explosion shared geometry
	_exp_sphere_mesh = SphereMesh.new()
	_exp_sphere_mesh.radius = 1.0
	_exp_sphere_mesh.height = 2.0
	_exp_sphere_mesh.radial_segments = 18
	_exp_sphere_mesh.rings = 12

	_exp_ring_mesh = TorusMesh.new()
	_exp_ring_mesh.inner_radius = 0.78
	_exp_ring_mesh.outer_radius = 1.0
	_exp_ring_mesh.rings = 28
	_exp_ring_mesh.ring_segments = 10

	_debris_mesh = BoxMesh.new()
	_debris_mesh.size = Vector3(0.26, 0.26, 2.2)


## Procedural lathe-revolved elongated Star Wars teardrop ArrayMesh around -Z.
## Leading bulbous nose is at z_front (UV.y = 0.0), max radius at z_bulb,
## tapering smoothly back to needle point at z_tail (UV.y = 1.0).
func _create_teardrop_mesh(
	max_radius: float,
	z_front: float,
	z_bulb: float,
	z_tail: float,
	radial_segments: int,
	nose_rings: int,
	tail_rings: int
) -> ArrayMesh:
	var profile_z: PackedFloat32Array = PackedFloat32Array()
	var profile_r: PackedFloat32Array = PackedFloat32Array()
	var profile_v: PackedFloat32Array = PackedFloat32Array()

	var total_len: float = maxf(z_tail - z_front, 0.001)
	var nose_len: float = maxf(z_bulb - z_front, 0.001)
	var tail_len: float = maxf(z_tail - z_bulb, 0.001)

	# Smooth rounded hemispherical bulbous nose (z_front -> z_bulb)
	for i: int in range(nose_rings + 1):
		var s: float = float(i) / float(nose_rings)
		var theta: float = s * (PI * 0.5)
		var z_val: float = z_bulb - nose_len * cos(theta)
		var r_val: float = max_radius * sin(theta)
		if i == 0:
			r_val = 0.001
		profile_z.append(z_val)
		profile_r.append(r_val)
		profile_v.append(clampf((z_val - z_front) / total_len, 0.0, 1.0))

	# Long razor-smooth pow(1 - u, 1.35) teardrop tail taper (z_bulb -> z_tail)
	for i: int in range(1, tail_rings + 1):
		var u: float = float(i) / float(tail_rings)
		# Concentrate extra rings near the bulbous shoulder and sharp tip
		var z_val: float = z_bulb + tail_len * u
		var r_val: float = max_radius * pow(maxf(1.0 - u, 0.0), 1.35)
		if i == tail_rings:
			r_val = 0.0005
		profile_z.append(z_val)
		profile_r.append(r_val)
		profile_v.append(clampf((z_val - z_front) / total_len, 0.0, 1.0))

	var ring_count: int = profile_z.size()
	var ring_verts: int = radial_segments + 1

	# Compute smooth analytical profile normals in (r, z) space
	var profile_nr: PackedFloat32Array = PackedFloat32Array()
	var profile_nz: PackedFloat32Array = PackedFloat32Array()
	profile_nr.resize(ring_count)
	profile_nz.resize(ring_count)

	for i: int in range(ring_count):
		var i_prev: int = maxi(i - 1, 0)
		var i_next: int = mini(i + 1, ring_count - 1)
		var dz: float = profile_z[i_next] - profile_z[i_prev]
		var dr: float = profile_r[i_next] - profile_r[i_prev]
		var n2: Vector2 = Vector2(dz, -dr)
		if i == 0:
			n2 = Vector2(0.0, -1.0)
		elif n2.length_squared() > 0.000001:
			n2 = n2.normalized()
		else:
			n2 = Vector2(1.0, 0.0)
		profile_nr[i] = n2.x
		profile_nz[i] = n2.y

	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()

	for i: int in range(ring_count):
		var z_val: float = profile_z[i]
		var r_val: float = profile_r[i]
		var v_coord: float = profile_v[i]
		var nr: float = profile_nr[i]
		var nz: float = profile_nz[i]

		for j: int in range(ring_verts):
			var u_coord: float = float(j) / float(radial_segments)
			var angle: float = u_coord * TAU
			var ca: float = cos(angle)
			var sa: float = sin(angle)

			vertices.append(Vector3(ca * r_val, sa * r_val, z_val))
			normals.append(Vector3(ca * nr, sa * nr, nz).normalized())
			uvs.append(Vector2(u_coord, v_coord))

	# Clockwise outward-facing triangles for Godot 4 cull_back
	for i: int in range(ring_count - 1):
		var row0: int = i * ring_verts
		var row1: int = (i + 1) * ring_verts
		for j: int in range(radial_segments):
			var v00: int = row0 + j
			var v10: int = row1 + j
			var v11: int = row1 + j + 1
			var v01: int = row0 + j + 1

			indices.append(v00)
			indices.append(v10)
			indices.append(v11)

			indices.append(v00)
			indices.append(v11)
			indices.append(v01)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func get_bolt_speed() -> float:
	return BOLT_SPEED


func fire(
	muzzle_transforms: Array[Transform3D],
	ship_velocity: Vector3,
	aim_point: Vector3,
	fire_mode: int,
	weapon_energy: float
) -> Dictionary:
	var empty_indices: Array[int] = []
	if _cooldown > 0.0 or muzzle_transforms.is_empty():
		return {
			"fired": false,
			"cannon_indices": empty_indices,
			"energy_cost": 0.0,
		}

	var cannon_indices: Array[int] = []
	var cooldown_duration: float = 0.095
	var energy_cost: float = 5.5
	var bolt_damage: float = 30.0

	match fire_mode:
		GameConfig.FireMode.LINKED:
			cannon_indices = [0, 1, 2]
			cooldown_duration = 0.20
			energy_cost = 12.5
			bolt_damage = 30.0
		GameConfig.FireMode.SALVO:
			cannon_indices = [0, 1, 2, 3, 4]
			cooldown_duration = 0.36
			energy_cost = 22.0
			bolt_damage = 32.0
		_:
			var raw_pattern: Array = ALT_PATTERN[_alt_step % ALT_PATTERN.size()]
			for idx_val: Variant in raw_pattern:
				cannon_indices.append(int(idx_val))
			cooldown_duration = 0.095
			energy_cost = 5.5
			bolt_damage = 30.0

	if weapon_energy < energy_cost:
		return {
			"fired": false,
			"cannon_indices": empty_indices,
			"energy_cost": 0.0,
		}

	var fired_indices: Array[int] = []
	for idx: int in cannon_indices:
		if idx < 0 or idx >= muzzle_transforms.size():
			continue
		var muzzle_xform: Transform3D = muzzle_transforms[idx]
		var muzzle_pos: Vector3 = muzzle_xform.origin
		var muzzle_fwd: Vector3 = (-muzzle_xform.basis.z).normalized()
		var to_aim: Vector3 = aim_point - muzzle_pos
		var dir: Vector3 = muzzle_fwd
		if to_aim.length_squared() > 4.0:
			var candidate: Vector3 = to_aim.normalized()
			if candidate.dot(muzzle_fwd) > 0.25:
				dir = candidate

		_spawn_bolt(muzzle_pos, dir, ship_velocity, bolt_damage)
		_spawn_muzzle_flash(muzzle_xform)
		fired_indices.append(idx)

	if fired_indices.is_empty():
		return {
			"fired": false,
			"cannon_indices": empty_indices,
			"energy_cost": 0.0,
		}

	if fire_mode == GameConfig.FireMode.ALTERNATING:
		_alt_step = (_alt_step + 1) % ALT_PATTERN.size()
	_cooldown = cooldown_duration

	return {
		"fired": true,
		"cannon_indices": fired_indices,
		"energy_cost": energy_cost,
	}


func _spawn_bolt(muzzle_pos: Vector3, dir: Vector3, ship_velocity: Vector3, damage: float) -> void:
	var bolt_node: Node3D = Node3D.new()
	add_child(bolt_node)

	var spawn_pos: Vector3 = muzzle_pos + dir * 1.6
	var up_ref: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var basis: Basis = Basis.looking_at(dir, up_ref)
	bolt_node.global_transform = Transform3D(basis, spawn_pos)
	bolt_node.scale = Vector3(1.0, 1.0, 0.16)

	# Layer 1: Inner Blinding Pure-White Core Teardrop
	var core_mi: MeshInstance3D = MeshInstance3D.new()
	core_mi.mesh = _core_mesh
	core_mi.material_override = _core_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	bolt_node.add_child(core_mi)

	# Layer 2: Outer Imperial Emerald-Green Plasma Mantle Teardrop
	var mantle_mi: MeshInstance3D = MeshInstance3D.new()
	mantle_mi.mesh = _mantle_mesh
	mantle_mi.material_override = _mantle_mat
	mantle_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mantle_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	bolt_node.add_child(mantle_mi)

	# Layer 3: Subtle Outer Soft Green Aura Halo
	var halo_mi: MeshInstance3D = MeshInstance3D.new()
	halo_mi.mesh = _halo_mesh
	halo_mi.material_override = _halo_mat
	halo_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	bolt_node.add_child(halo_mi)

	# Preserve exact convergence along dir while inheriting forward ship speed so boost never overtakes bolts
	var forward_inherit: float = maxf(ship_velocity.dot(dir), 0.0) * 0.35
	var bolt: BoltInstance = BoltInstance.new()
	bolt.root = bolt_node
	bolt.pos = spawn_pos
	bolt.vel = dir * (BOLT_SPEED + forward_inherit)
	bolt.age = 0.0
	bolt.damage = damage
	_bolts.append(bolt)


func _spawn_muzzle_flash(muzzle_xform: Transform3D) -> void:
	var flash_root: Node3D = Node3D.new()
	add_child(flash_root)
	flash_root.global_transform = muzzle_xform

	var core_mi: MeshInstance3D = MeshInstance3D.new()
	core_mi.mesh = _flash_sphere_mesh
	core_mi.material_override = _flash_core_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	flash_root.add_child(core_mi)

	# Starburst crossed flare planes
	var flare_angles: Array[float] = [0.0, 60.0, 120.0]
	for deg: float in flare_angles:
		var flare_mi: MeshInstance3D = MeshInstance3D.new()
		flare_mi.mesh = _flash_quad_mesh
		flare_mi.material_override = _flash_flare_mat
		flare_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flare_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		flare_mi.rotation_degrees = Vector3(0.0, 0.0, deg)
		flash_root.add_child(flare_mi)

	var light: OmniLight3D = OmniLight3D.new()
	light.light_color = Color(0.32, 1.0, 0.45)
	light.light_energy = 2.0
	light.omni_range = 12.0
	light.shadow_enabled = false
	flash_root.add_child(light)

	var flash: MuzzleFlashInstance = MuzzleFlashInstance.new()
	flash.root = flash_root
	flash.light = light
	flash.age = 0.0
	flash.duration = 0.065
	flash.base_scale = _rng.randf_range(0.45, 0.62)
	flash_root.scale = Vector3.ONE * flash.base_scale
	_muzzle_flashes.append(flash)


func update_bolts(delta: float, target_arena: TargetArena, is_ambush: bool) -> Array[Dictionary]:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)

	var hits: Array[Dictionary] = []

	# Update active laser bolts with swept-segment collision
	for i: int in range(_bolts.size() - 1, -1, -1):
		var bolt: BoltInstance = _bolts[i]
		var prev_pos: Vector3 = bolt.pos
		var new_pos: Vector3 = prev_pos + bolt.vel * delta
		bolt.age += delta

		var hit_occurred: bool = false
		if target_arena != null:
			var hit_res: Dictionary = target_arena.check_segment_hit(prev_pos, new_pos, bolt.damage, is_ambush)
			if bool(hit_res.get("hit", false)):
				hit_occurred = true
				hits.append(hit_res)
				var hit_pos: Vector3 = hit_res.get("position", new_pos)
				var is_shield: bool = bool(hit_res.get("shield_hit", false))
				var is_destroyed: bool = bool(hit_res.get("destroyed", false))
				var exp_scale: float = 2.6 if is_destroyed else (1.15 if is_shield else 0.95)
				spawn_explosion(hit_pos, exp_scale, is_shield and not is_destroyed)

		if hit_occurred or bolt.age >= BOLT_LIFETIME:
			if is_instance_valid(bolt.root):
				bolt.root.queue_free()
			_bolts.remove_at(i)
		else:
			bolt.pos = new_pos
			bolt.root.global_position = new_pos
			bolt.root.scale.z = clampf(bolt.age / 0.032, 0.16, 1.0)

	_update_muzzle_flashes(delta)
	_update_explosions(delta)

	return hits


func _update_muzzle_flashes(delta: float) -> void:
	for i: int in range(_muzzle_flashes.size() - 1, -1, -1):
		var flash: MuzzleFlashInstance = _muzzle_flashes[i]
		flash.age += delta
		var t: float = flash.age / flash.duration
		if t >= 1.0:
			if is_instance_valid(flash.root):
				flash.root.queue_free()
			_muzzle_flashes.remove_at(i)
		else:
			var shrink: float = maxf(1.0 - t * t, 0.01)
			flash.root.scale = Vector3.ONE * (flash.base_scale * (0.45 + 0.95 * shrink))
			flash.light.light_energy = 5.5 * shrink * shrink


func spawn_explosion(pos: Vector3, explosion_scale: float, is_shield: bool) -> void:
	var exp_root: Node3D = Node3D.new()
	add_child(exp_root)
	exp_root.global_position = pos

	var exp_inst: ExplosionInstance = ExplosionInstance.new()
	exp_inst.root = exp_root
	exp_inst.scale_factor = maxf(explosion_scale, 0.4)
	exp_inst.is_shield = is_shield
	exp_inst.duration = 0.42 if is_shield else (0.95 if explosion_scale >= 1.8 else 0.50)

	# Core flash sphere
	var core_mat: StandardMaterial3D = StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if is_shield:
		core_mat.albedo_color = Color(0.55, 0.95, 1.0, 0.85)
		core_mat.emission_enabled = true
		core_mat.emission = Color(0.35, 0.90, 1.0)
		core_mat.emission_energy_multiplier = 4.5
	else:
		core_mat.albedo_color = Color(1.0, 0.96, 0.80, 0.95)
		core_mat.emission_enabled = true
		core_mat.emission = Color(1.0, 0.92, 0.72)
		core_mat.emission_energy_multiplier = 6.5

	var core_mi: MeshInstance3D = MeshInstance3D.new()
	core_mi.mesh = _exp_sphere_mesh
	core_mi.material_override = core_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	exp_root.add_child(core_mi)

	# Outer fireball / shield bubble layer
	var outer_mat: StandardMaterial3D = StandardMaterial3D.new()
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	outer_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if is_shield:
		outer_mat.albedo_color = Color(0.12, 0.72, 1.0, 0.45)
		outer_mat.emission_enabled = true
		outer_mat.emission = Color(0.15, 0.78, 1.0)
		outer_mat.emission_energy_multiplier = 2.8
	else:
		outer_mat.albedo_color = Color(1.0, 0.48, 0.10, 0.85)
		outer_mat.emission_enabled = true
		outer_mat.emission = Color(1.0, 0.42, 0.06)
		outer_mat.emission_energy_multiplier = 4.5

	var outer_mi: MeshInstance3D = MeshInstance3D.new()
	outer_mi.mesh = _exp_sphere_mesh
	outer_mi.material_override = outer_mat
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outer_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	exp_root.add_child(outer_mi)

	# Expanding shockwave / hexagonal ripple ring
	var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if is_shield:
		ring_mat.albedo_color = Color(0.25, 0.90, 1.0, 0.88)
		ring_mat.emission_enabled = true
		ring_mat.emission = Color(0.20, 0.92, 1.0)
		ring_mat.emission_energy_multiplier = 3.8
	else:
		ring_mat.albedo_color = Color(1.0, 0.65, 0.20, 0.90)
		ring_mat.emission_enabled = true
		ring_mat.emission = Color(1.0, 0.58, 0.14)
		ring_mat.emission_energy_multiplier = 4.2

	var ring_mi: MeshInstance3D = MeshInstance3D.new()
	ring_mi.mesh = _exp_ring_mesh
	ring_mi.material_override = ring_mat
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	ring_mi.rotation = Vector3(
		_rng.randf_range(0.0, TAU),
		_rng.randf_range(0.0, TAU),
		_rng.randf_range(0.0, TAU)
	)
	exp_root.add_child(ring_mi)

	# Temporary high-impact flash OmniLight3D
	var light: OmniLight3D = OmniLight3D.new()
	light.light_color = Color(0.25, 0.88, 1.0) if is_shield else Color(1.0, 0.65, 0.24)
	light.light_energy = (5.5 if is_shield else 9.0) * exp_inst.scale_factor
	light.omni_range = (24.0 if is_shield else 42.0) * exp_inst.scale_factor
	light.shadow_enabled = false
	exp_root.add_child(light)

	# Flying glowing sparks / debris streaks
	var spark_count: int = 8 if is_shield else (14 if explosion_scale >= 1.5 else 10)
	for s_idx: int in range(spark_count):
		var debris_mat: StandardMaterial3D = StandardMaterial3D.new()
		debris_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		debris_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		debris_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		debris_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		debris_mat.emission_enabled = true

		if is_shield:
			var is_green_spark: bool = (s_idx % 2 == 0)
			var spark_col: Color = Color(0.20, 1.0, 0.42) if is_green_spark else Color(0.35, 0.92, 1.0)
			debris_mat.albedo_color = spark_col
			debris_mat.emission = spark_col
			debris_mat.emission_energy_multiplier = 4.2
		else:
			var palette: int = s_idx % 3
			var spark_col: Color = Color(1.0, 0.95, 0.72) if palette == 0 else (
				Color(1.0, 0.62, 0.14) if palette == 1 else Color(1.0, 0.30, 0.06)
			)
			debris_mat.albedo_color = spark_col
			debris_mat.emission = spark_col
			debris_mat.emission_energy_multiplier = 4.8

		var debris_mi: MeshInstance3D = MeshInstance3D.new()
		debris_mi.mesh = _debris_mesh
		debris_mi.material_override = debris_mat
		debris_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		debris_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

		var rand_dir: Vector3 = Vector3(
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-1.0, 1.0)
		).normalized()
		if rand_dir.length_squared() < 0.01:
			rand_dir = Vector3.UP

		var speed: float = _rng.randf_range(26.0, 68.0) * exp_inst.scale_factor
		var up_v: Vector3 = Vector3.UP if absf(rand_dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		debris_mi.basis = Basis.looking_at(rand_dir, up_v)

		var streak_scale: Vector3 = Vector3(
			_rng.randf_range(0.45, 0.95),
			_rng.randf_range(0.45, 0.95),
			_rng.randf_range(0.9, 2.1)
		) * (0.65 if is_shield else 1.0) * sqrt(exp_inst.scale_factor)
		debris_mi.scale = streak_scale
		exp_root.add_child(debris_mi)

		var piece: DebrisPiece = DebrisPiece.new()
		piece.mesh = debris_mi
		piece.vel = rand_dir * speed
		piece.rot_vel = Vector3(
			_rng.randf_range(-3.0, 3.0),
			_rng.randf_range(-3.0, 3.0),
			_rng.randf_range(-3.0, 3.0)
		)
		piece.base_scale = streak_scale
		exp_inst.debris.append(piece)

	exp_inst.light = light
	exp_inst.core_mesh = core_mi
	exp_inst.outer_mesh = outer_mi
	exp_inst.ring_mesh = ring_mi
	exp_inst.core_mat = core_mat
	exp_inst.outer_mat = outer_mat
	exp_inst.ring_mat = ring_mat
	_explosions.append(exp_inst)


func _update_explosions(delta: float) -> void:
	for i: int in range(_explosions.size() - 1, -1, -1):
		var exp_inst: ExplosionInstance = _explosions[i]
		exp_inst.age += delta
		var t: float = exp_inst.age / exp_inst.duration
		if t >= 1.0:
			if is_instance_valid(exp_inst.root):
				exp_inst.root.queue_free()
			_explosions.remove_at(i)
			continue

		var ease_out: float = 1.0 - pow(1.0 - t, 3.0)
		var fade: float = pow(1.0 - t, 1.7)
		var sc: float = exp_inst.scale_factor

		if exp_inst.is_shield:
			var core_s: float = (0.8 + 2.4 * ease_out) * sc
			var outer_s: float = (1.4 + 4.8 * ease_out) * sc
			var ring_s: float = (1.6 + 6.5 * ease_out) * sc
			exp_inst.core_mesh.scale = Vector3.ONE * core_s
			exp_inst.outer_mesh.scale = Vector3.ONE * outer_s
			exp_inst.ring_mesh.scale = Vector3(ring_s, ring_s, ring_s * 0.4)

			exp_inst.core_mat.albedo_color.a = 0.85 * pow(1.0 - t, 2.2)
			exp_inst.outer_mat.albedo_color.a = 0.45 * fade
			exp_inst.ring_mat.albedo_color.a = 0.90 * fade
			exp_inst.light.light_energy = 5.5 * sc * fade * fade
		else:
			var core_s: float = (1.1 + 3.8 * ease_out) * sc
			var outer_s: float = (1.5 + 6.8 * ease_out) * sc
			var ring_s: float = (1.8 + 11.5 * ease_out) * sc
			exp_inst.core_mesh.scale = Vector3.ONE * core_s
			exp_inst.outer_mesh.scale = Vector3.ONE * outer_s
			exp_inst.ring_mesh.scale = Vector3(ring_s, ring_s, ring_s * 0.35)

			var core_fade: float = pow(maxf(1.0 - t * 1.45, 0.0), 2.0)
			exp_inst.core_mat.albedo_color.a = 0.95 * core_fade
			exp_inst.outer_mat.albedo_color = Color(1.0, lerpf(0.55, 0.14, t), lerpf(0.14, 0.02, t), 0.88 * fade)
			exp_inst.outer_mat.emission = Color(1.0, lerpf(0.52, 0.10, t), 0.04)
			exp_inst.ring_mat.albedo_color.a = 0.92 * pow(1.0 - t, 1.5)
			exp_inst.light.light_energy = 9.0 * sc * fade * fade

		var drag: float = exp(-2.4 * delta)
		for piece: DebrisPiece in exp_inst.debris:
			piece.mesh.position += piece.vel * delta
			piece.vel *= drag
			piece.mesh.scale = piece.base_scale * maxf(1.0 - t * 0.92, 0.04)
			var mat: StandardMaterial3D = piece.mesh.material_override as StandardMaterial3D
			if mat != null:
				mat.albedo_color.a = fade
