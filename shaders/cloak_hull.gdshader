shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;

uniform vec4 albedo_color : source_color = vec4(0.32, 0.35, 0.39, 1.0);
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_strength = 1.0;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.62;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.42;

uniform float cloak_amount : hint_range(0.0, 1.0) = 0.0;
uniform float cloak_time = 0.0;
uniform float is_interior : hint_range(0.0, 1.0) = 0.0;
uniform float cockpit_view : hint_range(0.0, 1.0) = 0.0;

// Static transform mapping each GLB MeshInstance3D vertex into TiePhantomShip local space
// (nose/wingtips at z = -6.68, cockpit around z = -1.37..0.5, aft engines at z = +4.825).
uniform mat4 mesh_to_ship = mat4(1.0);

varying vec3 local_pos;
varying vec3 ship_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Returns vec2(edge_distance, cell_hash) for a crisp hexagonal energy lattice.
vec2 hex_lattice(vec2 p) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = vec2(0.5, 0.8660254);
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	vec2 cell_id = p - gv;
	vec2 av = abs(gv);
	float d = max(dot(av, h), av.x);
	float edge_dist = 0.5 - d;
	return vec2(edge_dist, hash21(floor(cell_id * 2.0 + 0.5)));
}

// Triplanar hex lattice in ship-local coordinates so every wing and panel has seam-free cells.
vec2 triplanar_hex(vec3 pos, vec3 nrm, float scale) {
	vec3 a = abs(nrm);
	vec3 a2 = a * a;
	vec3 w = a2 * a2;
	w /= max(w.x + w.y + w.z, 0.0001);
	vec2 hx = hex_lattice(pos.zy * scale);
	vec2 hy = hex_lattice(pos.xz * scale);
	vec2 hz = hex_lattice(pos.xy * scale);
	return hx * w.x + hy * w.y + hz * w.z;
}

void vertex() {
	local_pos = (mesh_to_ship * vec4(VERTEX, 1.0)).xyz;
	ship_normal = normalize((mesh_to_ship * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n_view = normalize(NORMAL);
	vec3 v_dir = normalize(VIEW);
	float ndotv = clamp(dot(n_view, v_dir), 0.0, 1.0);
	float one_minus_ndotv = max(1.0 - ndotv, 0.0001);
	float fresnel = pow(one_minus_ndotv, 2.8);
	float tight_fresnel = pow(one_minus_ndotv, 4.2);

	// Subtle Stygium plasma ripple along the wave front so the sweep feels alive.
	float wave_ripple = (value_noise(local_pos.xy * 1.4 + vec2(cloak_time * 1.8, -cloak_time * 1.1)) - 0.5) * 0.42
		+ sin(local_pos.x * 2.6 + cloak_time * 4.5) * 0.08
		+ cos(local_pos.y * 2.6 - cloak_time * 3.8) * 0.08;

	// Sweep smoothly front-to-back from ahead of nose (-7.9) to past aft engines (+6.3).
	float wave_z = mix(-7.9, 6.3, cloak_amount);
	float z_eval = local_pos.z + wave_ripple;
	float dist_behind = wave_z - z_eval;

	// phase: 0.0 = uncloaked solid durasteel, 1.0 = fully cloaked optical stealth.
	float raw_phase = smoothstep(-0.62, 0.62, dist_behind);
	float phase = raw_phase * smoothstep(0.0, 0.025, cloak_amount);

	// Wave front masks (vanish cleanly at exact cloak_amount = 0.0 or 1.0).
	float wave_active = smoothstep(0.0, 0.03, cloak_amount) * (1.0 - smoothstep(0.955, 1.0, cloak_amount));
	float d_core = dist_behind / 0.17;
	float d_band = dist_behind / 0.54;
	float d_violet = (dist_behind - 0.34) / 0.42;
	float wave_core = exp(-(d_core * d_core)) * wave_active;
	float wave_band = exp(-(d_band * d_band)) * wave_active;
	float violet_band = exp(-(d_violet * d_violet)) * wave_active;

	// Crisp hexagonal energy lattice + Rebel Assault II wireframe contour shimmer.
	vec3 sn = normalize(ship_normal);
	vec2 hex_main = triplanar_hex(local_pos, sn, 2.65);
	float hex_line = 1.0 - smoothstep(0.015, 0.068, hex_main.x);
	float hex_pulse = 0.55 + 0.45 * sin(cloak_time * 5.2 + hex_main.y * 18.0 - local_pos.z * 1.4);

	float wire_z = smoothstep(0.93, 0.99, abs(sin(local_pos.z * 7.5 - cloak_time * 2.2)));
	float wire_xy = smoothstep(0.95, 0.995, abs(sin((local_pos.x + local_pos.y) * 5.5 + cloak_time * 1.4)));
	float wireframe = max(hex_line * 0.85, max(wire_z, wire_xy) * 0.55);

	// Stygium HDR palette: blazing electric cyan/ice-blue + stygium-violet edge.
	vec3 stygium_cyan = vec3(0.2, 2.8, 5.0);
	vec3 stygium_violet = vec3(1.6, 0.4, 3.8);
	vec3 wave_emission = stygium_cyan * (wave_core * (1.15 + 0.85 * hex_line) + wave_band * (0.28 + 1.05 * hex_line * hex_pulse))
		+ stygium_violet * violet_band * (0.45 + 0.95 * hex_line);

	// 1st-person cockpit interior remains readable with a tactical stealth-cyan tint.
	float interior_cockpit = is_interior * cockpit_view;
	float effective_phase = phase * (1.0 - interior_cockpit);

	vec3 base_emission = emission_color.rgb * emission_strength;

	if (interior_cockpit > 0.5) {
		// Readable stealth cockpit interior in 1st-person view.
		vec3 stealth_tint = mix(albedo_color.rgb, albedo_color.rgb * vec3(0.72, 0.96, 1.18) + vec3(0.012, 0.036, 0.055), phase * 0.75);
		float console_scan = smoothstep(0.90, 0.99, sin(local_pos.z * 18.0 + cloak_time * 4.0)) * 0.12 * phase;
		vec3 cockpit_glow = vec3(0.08, 0.55, 0.95) * (fresnel * 0.24 * phase + hex_line * 0.08 * phase + console_scan);

		ALBEDO = stealth_tint;
		METALLIC = metallic_val;
		ROUGHNESS = roughness_val;
		SPECULAR = 0.5;
		EMISSION = base_emission * mix(1.0, 0.85, phase) + wave_emission * 0.28 + cockpit_glow;
		ALPHA = FRONT_FACING ? 1.0 : 0.0;
	} else if (FRONT_FACING) {
		// Optical refraction distortion of background space/ships behind the cloaked hull.
		float shimmer_t = cloak_time * 3.1;
		float n1 = value_noise(local_pos.xy * 2.2 + vec2(shimmer_t, -shimmer_t * 0.6));
		float n2 = value_noise(local_pos.zy * 2.2 + vec2(-shimmer_t * 0.7, shimmer_t * 0.9));
		vec2 ripple_dir = vec2(n1 - 0.5, n2 - 0.5) * 2.0;

		float distort_mag = (0.011 + 0.020 * fresnel + 0.014 * wave_band) * max(effective_phase, wave_band);
		vec2 refract_offset = (n_view.xy * 0.016 + ripple_dir * 0.012) * (0.45 + 1.15 * fresnel) * effective_phase
			+ ripple_dir * (distort_mag * 0.45);

		// Subtle chromatic light-bending across Stygium crystal cloak field.
		vec2 uv_r = clamp(SCREEN_UV + refract_offset * 1.16, vec2(0.001), vec2(0.999));
		vec2 uv_g = clamp(SCREEN_UV + refract_offset, vec2(0.001), vec2(0.999));
		vec2 uv_b = clamp(SCREEN_UV + refract_offset * 0.84, vec2(0.001), vec2(0.999));
		vec3 refract_bg = vec3(
			texture(screen_texture, uv_r).r,
			texture(screen_texture, uv_g).g,
			texture(screen_texture, uv_b).b
		);

		// Ghostly Rebel Assault II wireframe/hex flicker + electric cyan Fresnel silhouette shimmer.
		float flicker = 0.55 + 0.45 * sin(cloak_time * 7.5 + local_pos.z * 2.4 + hex_main.y * 12.0);
		float shimmer_boost = mix(1.0, 1.25, cockpit_view);
		vec3 stealth_rim = mix(vec3(0.14, 0.82, 1.55), vec3(0.65, 0.35, 1.45), 0.25 + 0.25 * sin(cloak_time * 2.4 + local_pos.z))
			* (tight_fresnel * 1.15 + fresnel * 0.28) * effective_phase * shimmer_boost;
		vec3 ghost_wire = vec3(0.12, 0.78, 1.35) * wireframe * (0.10 + 0.32 * fresnel) * flicker * effective_phase * shimmer_boost;

		// Energy-conserving blend: solid hull dissolves seamlessly into optical refraction.
		float cloak_alpha = mix(0.86, 0.78, cockpit_view);
		float out_alpha = mix(1.0, cloak_alpha, effective_phase);
		float solid_weight = 1.0 - effective_phase;

		ALBEDO = albedo_color.rgb * solid_weight;
		METALLIC = metallic_val * solid_weight;
		ROUGHNESS = mix(roughness_val, 0.18, effective_phase);
		SPECULAR = mix(0.5, 0.12, effective_phase);

		// Refracted background scaled by out_alpha * effective_phase prevents double-brightness in blend_mix.
		vec3 refract_contrib = refract_bg * out_alpha * effective_phase;
		EMISSION = base_emission * solid_weight + refract_contrib + wave_emission + stealth_rim + ghost_wire;
		ALPHA = out_alpha;
	} else {
		// Backfaces stay invisible on solid uncloaked regions (zero sorting issues),
		// revealing only the glowing cutaway hex ring and faint inner holographic shimmer.
		float inner_alpha = clamp(wave_band * 0.52 + effective_phase * (0.04 + 0.11 * wireframe * fresnel), 0.0, 0.65);
		vec3 inner_ghost = vec3(0.12, 0.68, 1.25) * wireframe * 0.28 * effective_phase;

		ALBEDO = vec3(0.0);
		METALLIC = 0.0;
		ROUGHNESS = 0.4;
		SPECULAR = 0.0;
		EMISSION = wave_emission * 0.68 + inner_ghost;
		ALPHA = inner_alpha;
	}
}
