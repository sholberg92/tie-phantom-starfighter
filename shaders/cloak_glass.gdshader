shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float cockpit_mode : hint_range(0.0, 1.0) = 0.0;
uniform float cloak_amount : hint_range(0.0, 1.0) = 0.0;
uniform float cloak_time = 0.0;
uniform float fire_flash : hint_range(0.0, 1.0) = 0.0;

// Static transform mapping the DarkWindow MeshInstance3D into TiePhantomShip local space.
uniform mat4 mesh_to_ship = mat4(1.0);

varying vec3 local_pos;
varying vec3 ship_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec2 hex_lattice(vec2 p) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = vec2(0.5, 0.8660254);
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	vec2 cell_id = p - gv;
	vec2 av = abs(gv);
	float d = max(dot(av, h), av.x);
	return vec2(0.5 - d, hash21(floor(cell_id * 2.0 + 0.5)));
}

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
	float fresnel = pow(one_minus_ndotv, 2.6);
	float om2 = one_minus_ndotv * one_minus_ndotv;
	float edge_glint = om2 * om2;

	// Synchronized with cloak_hull.gdshader so the Stygium wave sweeps across hull + glass together.
	float wave_ripple = sin(local_pos.x * 3.2 + cloak_time * 4.5) * 0.08
		+ cos(local_pos.y * 3.2 - cloak_time * 3.8) * 0.08;
	float wave_z = mix(-7.9, 6.3, cloak_amount);
	float z_eval = local_pos.z + wave_ripple;
	float dist_behind = wave_z - z_eval;

	float phase = smoothstep(-0.62, 0.62, dist_behind) * smoothstep(0.0, 0.025, cloak_amount);
	float wave_active = smoothstep(0.0, 0.03, cloak_amount) * (1.0 - smoothstep(0.955, 1.0, cloak_amount));
	float d_core = dist_behind / 0.16;
	float d_band = dist_behind / 0.50;
	float d_violet = (dist_behind - 0.32) / 0.38;
	float wave_core = exp(-(d_core * d_core)) * wave_active;
	float wave_band = exp(-(d_band * d_band)) * wave_active;
	float violet_band = exp(-(d_violet * d_violet)) * wave_active;

	// Fine Stygium hexagonal energy mesh across the 10 armored canopy glass panes.
	vec3 sn = normalize(ship_normal);
	vec2 hex_fine = triplanar_hex(local_pos, sn, 6.2);
	float hex_line = 1.0 - smoothstep(0.014, 0.062, hex_fine.x);
	float hex_cell_pulse = 0.5 + 0.5 * sin(cloak_time * 5.8 + hex_fine.y * 20.0 - local_pos.y * 4.0);

	// Flowing scanlines & radial Stygium ripples across canopy panes when cloaked.
	float scanline = 0.5 + 0.5 * sin(local_pos.y * 68.0 - cloak_time * 11.0);
	float scan_band = smoothstep(0.84, 0.99, sin(local_pos.y * 6.5 - cloak_time * 3.2 + local_pos.x * 2.0));
	float ripple_ring = smoothstep(0.75, 0.98, sin(length(local_pos.xy) * 14.0 - cloak_time * 4.6));

	vec3 stygium_cyan = vec3(0.22, 2.6, 4.8);
	vec3 stygium_violet = vec3(1.5, 0.38, 3.6);

	// 3rd-person (CHASE / ORBIT): dark smoked reflective Imperial glass dissolving with the wave.
	vec3 ext_albedo = vec3(0.016, 0.024, 0.036);
	float ext_alpha_solid = mix(0.72, 0.90, fresnel);
	float ext_alpha_cloaked = 0.05 + 0.15 * fresnel + 0.12 * hex_line * fresnel;
	float ext_alpha = mix(ext_alpha_solid, ext_alpha_cloaked, phase) + wave_band * 0.48;

	vec3 ext_wave_em = stygium_cyan * (wave_core * 1.15 + wave_band * (0.35 + 1.0 * hex_line))
		+ stygium_violet * violet_band * (0.45 + 0.85 * hex_line);
	vec3 ext_cloak_em = (vec3(0.15, 0.88, 1.55) * (edge_glint * 0.95 + hex_line * 0.32 * hex_cell_pulse * (0.25 + 0.75 * fresnel))
		+ vec3(0.55, 0.25, 1.25) * ripple_ring * 0.22 * fresnel) * phase;
	vec3 ext_emission = ext_wave_em + ext_cloak_em;

	// 1st-person (COCKPIT): crystal-clear armored canopy glass with edge glint + electric Stygium hex/scanline ripples.
	vec3 int_albedo = vec3(0.07, 0.14, 0.22);
	float int_alpha_clear = mix(0.075, 0.23, fresnel);
	float int_cloak_shimmer_alpha = (0.04 + 0.12 * fresnel + 0.08 * hex_line * (0.35 + 0.65 * fresnel) + 0.05 * scan_band) * phase;
	float int_alpha = mix(int_alpha_clear, 0.065 + int_cloak_shimmer_alpha, phase) + wave_band * 0.30;

	// Subtle cool armored-glass edge sheen even when uncloaked so panes remain tangible.
	vec3 int_base_glint = vec3(0.14, 0.26, 0.38) * edge_glint * (1.0 - phase * 0.5) * 0.55;
	vec3 int_wave_em = (stygium_cyan * (wave_core * 0.75 + wave_band * (0.22 + 0.85 * hex_line))
		+ stygium_violet * violet_band * (0.32 + 0.70 * hex_line)) * 0.72;
	vec3 int_cloak_em = (
		vec3(0.16, 0.95, 1.75) * (hex_line * (0.14 + 0.42 * fresnel + 0.35 * ripple_ring) * hex_cell_pulse)
		+ vec3(0.62, 0.26, 1.45) * (ripple_ring * (0.10 + 0.28 * fresnel) + hex_line * 0.12 * scan_band)
		+ vec3(0.12, 0.78, 1.35) * (scanline * 0.035 + scan_band * 0.14 + edge_glint * 0.52)
	) * phase;
	vec3 int_emission = int_base_glint + int_wave_em + int_cloak_em;

	// Subtle Imperial green laser cannon flash reflection across the canopy glass.
	vec3 laser_glint = vec3(0.25, 1.35, 0.32) * fire_flash * (0.10 + 0.45 * fresnel) * mix(0.65, 1.0, cockpit_mode);

	ALBEDO = mix(ext_albedo, int_albedo, cockpit_mode) * (1.0 - phase * 0.85);
	METALLIC = mix(0.18, 0.06, cockpit_mode) * (1.0 - phase * 0.8);
	ROUGHNESS = mix(0.06, 0.09, cockpit_mode);
	SPECULAR = mix(0.92, 0.68, cockpit_mode);
	EMISSION = mix(ext_emission, int_emission, cockpit_mode) + laser_glint;
	ALPHA = clamp(mix(ext_alpha, int_alpha, cockpit_mode), 0.02, 0.96);
}
