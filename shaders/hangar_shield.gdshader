shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform vec3 ship_world_pos = vec3(0.0, 0.0, 0.0);
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec3 shield_color = vec3(0.14, 0.68, 1.25);
uniform vec3 rim_color = vec3(0.45, 0.95, 1.65);

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * value_noise(p);
		p = p * 2.04 + vec2(5.7, -3.9);
		a *= 0.5;
	}
	return v;
}

// Returns vec2(distance_to_hex_edge, cell_random_hash)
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

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV;
	// Match the 48m x 26m hangar opening aspect ratio so hexagons remain equilateral
	vec2 aspect_uv = vec2(uv.x * 1.84615, uv.y);

	// Subtle view-angle Fresnel boost (keeps straight-through visibility crystal clear)
	float ndotv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fresnel = pow(max(1.0 - ndotv, 0.0001), 2.1);

	// 1. Living atmospheric Magcon plasma curtain shimmer
	float plasma_a = fbm(aspect_uv * vec2(3.4, 4.8) + vec2(TIME * 0.14, -TIME * 0.36));
	float plasma_b = fbm(aspect_uv * vec2(6.2, 3.0) + vec2(-TIME * 0.22, TIME * 0.26));
	float curtain_shimmer = 0.62 + 0.38 * (plasma_a * 0.62 + plasma_b * 0.38);

	// 2. Crisp hexagonal Magcon energy lattice
	vec2 warp = vec2(plasma_a - 0.5, plasma_b - 0.5) * 0.012;
	vec2 hex = hex_lattice((aspect_uv + warp) * 16.5);
	float hex_line = 1.0 - smoothstep(0.014, 0.068, hex.x);
	float hex_cell_pulse = 0.5 + 0.5 * sin(TIME * 2.6 + hex.y * 28.0 - uv.y * 6.5);

	// 3. Flowing horizontal Magcon containment scanlines & sweeping energy curtains
	float fine_scan = 0.5 + 0.5 * sin(uv.y * 195.0 - TIME * 5.0);
	float sweep_wave = smoothstep(0.74, 0.99, sin(uv.y * 12.5 - TIME * 2.15 + sin(uv.x * 6.28318) * 0.42));
	float counter_sweep = smoothstep(0.84, 0.99, sin(uv.y * 23.0 + TIME * 3.1 - uv.x * 3.5));

	// 4. Intense crackling edge glow along all 4 perimeter emitter borders
	float edge_x_m = min(uv.x, 1.0 - uv.x) * 48.0;
	float edge_y_m = min(uv.y, 1.0 - uv.y) * 26.0;
	float edge_m = min(edge_x_m, edge_y_m);

	float border_core = exp(-edge_m * 1.75);
	float border_glow = exp(-edge_m * 0.42);
	float perim_coord = edge_x_m < edge_y_m ? uv.y * 26.0 : uv.x * 48.0;
	float crackle_hi = value_noise(vec2(perim_coord * 2.4, TIME * 9.5));
	float crackle_lo = value_noise(vec2(perim_coord * 5.5 - TIME * 6.0, TIME * 4.5));
	float edge_crackle = smoothstep(0.36, 0.88, crackle_hi * 0.65 + crackle_lo * 0.35);

	// Emitter pylon anchor hotspots along port & starboard borders (4 pylons per side)
	float side_mask = exp(-edge_x_m * 1.35);
	float pylon_anchors = pow(0.5 + 0.5 * sin(uv.y * 25.1327 - 1.5708), 4.0) * side_mask;

	// 5. Live 3D pass-through disturbance ripple (triggers whenever ship is within 18m)
	float ship_dist = distance(world_pos, ship_world_pos);
	float prox_18 = 1.0 - smoothstep(0.6, 18.0, ship_dist);
	float ripple_reach = 1.0 - smoothstep(0.0, 21.0, ship_dist);
	float ripple_env = clamp(
		prox_18 * (0.38 + 0.62 * ripple_strength) + ripple_strength * ripple_reach * 0.55,
		0.0,
		1.0
	);

	float ring_primary = pow(0.5 + 0.5 * sin(ship_dist * 1.45 - TIME * 13.5), 4.0);
	float ring_secondary = pow(0.5 + 0.5 * sin(ship_dist * 2.85 - TIME * 20.5 + 0.9), 5.0);
	float core_impact = exp(-(ship_dist * ship_dist) / 18.0);
	float hex_flare = hex_line * (0.45 + 1.55 * (0.5 + 0.5 * sin(TIME * 16.0 + hex.y * 42.0)));

	float ripple_energy = ripple_env * (
		core_impact * 1.15
		+ ring_primary * 0.85
		+ ring_secondary * 0.45
		+ hex_flare * 0.72
	);

	// Combine ambient field color (strictly kept <= 1.75 peak for crisp low-bloom clarity)
	vec3 base_field = shield_color * (
		0.68 * curtain_shimmer
		+ 0.10 * fine_scan
		+ 0.24 * sweep_wave
		+ 0.14 * counter_sweep
		+ 0.30 * hex_line * (0.55 + 0.45 * hex_cell_pulse)
		+ 0.22 * fresnel
	);

	vec3 edge_field = rim_color * (
		border_glow * 0.48
		+ border_core * (0.72 + 0.52 * edge_crackle)
		+ pylon_anchors * 0.42
	);

	vec3 ambient_col = min(base_field + edge_field, vec3(1.75));

	// Blazing pass-through plasma flare (capped cleanly around ~2.4)
	vec3 hot_plasma = mix(rim_color, vec3(1.18, 1.88, 2.40), clamp(core_impact * 0.75 + ring_primary * 0.35, 0.0, 1.0));
	vec3 final_col = min(ambient_col + hot_plasma * ripple_energy * 1.25, vec3(2.40));

	// Center alpha ~0.14..0.28 so interior hangar & exterior space vistas stay crystal clear
	float center_alpha = 0.14
		+ 0.07 * curtain_shimmer
		+ 0.04 * hex_line
		+ 0.03 * sweep_wave
		+ 0.07 * fresnel;
	float edge_alpha = border_glow * 0.22 + border_core * (0.36 + 0.18 * edge_crackle) + pylon_anchors * 0.14;
	float ripple_alpha = ripple_energy * 0.54;

	ALBEDO = final_col;
	ALPHA = clamp(center_alpha + edge_alpha + ripple_alpha, 0.08, 0.94);
}
