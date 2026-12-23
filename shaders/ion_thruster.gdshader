shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Reusable volumetric supersonic ion thruster plume shader.
// Designed for an open-ended procedural tapered jet cone where:
//   UV.x = 0.0..1.0 around circumference (seamless periodic turbulence)
//   UV.y = 0.0 at hot recessed nozzle throat -> 1.0 at feathered exhaust tail.
// Also reusable with cyan-white uniforms on capital-ship engines (e.g. Star Destroyer).

uniform vec3 core_color = vec3(3.4, 1.85, 0.85);
uniform vec3 mid_color = vec3(2.8, 0.42, 0.08);
uniform vec3 outer_color = vec3(1.1, 0.08, 0.02);
uniform vec3 boost_color = vec3(0.55, 0.95, 2.8);

uniform float throttle_drive : hint_range(0.0, 1.8) = 0.75;
uniform float boost_amount : hint_range(0.0, 1.0) = 0.0;
uniform float cloak_fade : hint_range(0.0, 1.0) = 1.0;
uniform float time_scale = 18.0;
uniform float diamond_count = 4.5;

// Optional layering controls (defaults work out of the box for single-layer use).
uniform float intensity : hint_range(0.0, 3.0) = 1.0;
uniform float edge_power : hint_range(0.5, 4.0) = 1.65;
uniform float noise_amount : hint_range(0.0, 1.0) = 0.36;
uniform float diamond_strength : hint_range(0.0, 2.5) = 1.0;
uniform float phase_offset = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

// Seamless periodic value noise in X (period_x must be integer >= 1.0) to avoid cylindrical UV seams.
float periodic_noise(vec2 p, float period_x) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	float ix0 = mod(i.x, period_x);
	float ix1 = mod(i.x + 1.0, period_x);

	float a = hash21(vec2(ix0, i.y));
	float b = hash21(vec2(ix1, i.y));
	float c = hash21(vec2(ix0, i.y + 1.0));
	float d = hash21(vec2(ix1, i.y + 1.0));

	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float plasma_fbm(vec2 uv, float scroll_t) {
	float v = 0.0;
	float amp = 0.54;
	// Octave 1: fast primary streaming ion filaments
	v += amp * periodic_noise(vec2(uv.x * 6.0 + uv.y * 0.45, uv.y * 5.0 - scroll_t), 6.0);
	amp *= 0.5;
	// Octave 2: faster turbulent eddies
	v += amp * periodic_noise(vec2(uv.x * 12.0 - uv.y * 0.85, uv.y * 10.5 - scroll_t * 1.48), 12.0);
	amp *= 0.5;
	// Octave 3: fine high-frequency plasma flicker
	v += amp * periodic_noise(vec2(uv.x * 24.0 + uv.y * 1.25, uv.y * 21.0 - scroll_t * 2.15), 24.0);
	return v;
}

void vertex() {
	// Subtle supersonic micro-flutter along the feathered tail; throat (UV.y == 0) stays anchored.
	float tail_flex = UV.y * UV.y;
	float drive_amp = clamp(throttle_drive, 0.0, 1.8) * (1.0 + boost_amount * 0.55);
	float wave = sin(UV.y * 14.0 - TIME * time_scale * 1.15 + phase_offset)
		* cos(UV.x * 6.2831853 * 2.0 + TIME * 9.0 + phase_offset);
	VERTEX += NORMAL * (wave * 0.014 * tail_flex * drive_amp);
}

void fragment() {
	float drive = clamp(throttle_drive, 0.0, 1.8);
	float boost = clamp(boost_amount, 0.0, 1.0);
	float cloak = clamp(cloak_fade, 0.0, 1.0);
	float y = clamp(UV.y, 0.0, 1.0);

	// View-angle volumetric edge feathering: smooth continuous plasma even from aft chase view
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge_feather = mix(0.26, 1.0, pow(clamp(ndotv, 0.0, 1.0), edge_power)) * smoothstep(0.0, 0.18, ndotv);
	float core_axis = pow(clamp(ndotv, 0.0, 1.0), edge_power * 1.2 + 0.25);

	// High-speed flowing turbulent ionized plasma noise scrolling aft.
	float scroll_t = TIME * time_scale + phase_offset * 4.3;
	float fbm = plasma_fbm(UV, scroll_t);
	float fine_flicker = 0.93 + 0.07 * sin(TIME * 42.0 + phase_offset) * cos(TIME * 27.0 - y * 8.0);

	// Smooth throttle modulation:
	// - At 0.0 (parked/landed): engines shut down cleanly to a faint internal ember only.
	// - Cruise 0.5..1.0: continuous supersonic plasma flame stream with glowing Mach shock diamonds inside.
	// - Boost -> 1.0: blazing elongated afterburner plasma jet with ionized outer core fringe.
	float active_jet = smoothstep(0.05, 0.35, drive);
	float axial_power = mix(3.8, 1.05, clamp(drive * 0.72 + boost * 0.32, 0.0, 1.0));
	float axial_tail = pow(clamp(1.0 - y, 0.0, 1.0), axial_power) * smoothstep(1.0, 0.72, y);
	float nozzle_entry = smoothstep(0.0, 0.035, y);

	// Subtle simmering ember right inside the nozzle throat; shuts down cleanly when parked (drive == 0).
	float throat_ember = exp(-y * mix(14.0, 4.2, active_jet)) * (0.05 + 0.95 * active_jet);
	float ember_simmer = 0.86 + 0.14 * sin(TIME * 9.5 + phase_offset + fbm * 4.0);

	// Pulsing supersonic Mach shock diamonds nested cleanly inside the continuous flame body.
	float pulse_jitter = sin(TIME * 26.0 + phase_offset) * 0.08;
	float diamond_wave = pow(0.5 + 0.5 * cos(y * diamond_count * 6.28318 - 0.6 + pulse_jitter), 3.2) * (1.0 - y);
	float diamond_mask = diamond_wave * active_jet * diamond_strength * (0.62 + boost * 1.15) * smoothstep(0.02, 0.10, y);

	// Combine continuous turbulent plasma flame body with inner Mach compression nodes.
	float turb_mod = mix(1.0, 0.64 + 0.72 * fbm, noise_amount * (0.30 + 0.70 * y));
	float jet_density = axial_tail * nozzle_entry * turb_mod * active_jet;
	float body_energy = (throat_ember * ember_simmer * 0.72 + jet_density * (1.05 + drive * 0.58)) * edge_feather;
	float shock_energy = diamond_mask * edge_feather * (0.50 + 0.65 * core_axis) * (0.85 + 0.30 * fbm);

	// Temperature color ramp: incandescent core -> fiery mid plasma -> deep feathered outer exhaust.
	float heat = clamp((1.0 - y * 1.18) * (0.45 + 0.55 * core_axis) + diamond_mask * 0.75 + throat_ember * 0.55, 0.0, 1.0);
	vec3 plasma_col = mix(outer_color, mid_color, smoothstep(0.06, 0.56, heat));
	plasma_col = mix(plasma_col, core_color, smoothstep(0.54, 0.96, heat));

	// Afterburner boost ionization: intense hot core + violet-blue ionized outer core fringe.
	float outer_fringe = pow(clamp(1.0 - core_axis, 0.0, 1.0), 1.45) * edge_feather;
	vec3 boost_fringe = boost_color * boost * (outer_fringe * (0.55 + 0.65 * fbm) * axial_tail + diamond_mask * 0.38);
	vec3 diamond_col = mix(core_color, mix(core_color, boost_color, 0.35), boost) * shock_energy;

	float master_scale = mix(0.32, 1.05, clamp(drive * 0.85, 0.0, 1.0)) * (1.0 + boost * 0.38) * intensity * fine_flicker;
	vec3 final_rgb = (plasma_col * body_energy + diamond_col + boost_fringe * (0.65 + 0.35 * drive)) * master_scale * cloak;
	float final_alpha = clamp((body_energy + shock_energy * 0.85 + outer_fringe * boost * 0.35 * axial_tail) * cloak, 0.0, 1.0);

	ALBEDO = final_rgb;
	ALPHA = final_alpha;
}
