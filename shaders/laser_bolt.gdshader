shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec3 head_color = vec3(0.15, 4.2, 0.45);
uniform vec3 tail_color = vec3(0.02, 2.2, 0.16);
uniform float intensity = 1.0;
uniform float base_alpha = 0.95;
uniform float edge_power = 0.75;
uniform float min_radial = 0.32;
uniform float tail_fade_start = 0.25;
uniform float tail_fade_power = 1.05;
uniform float shimmer_amount = 0.06;
uniform float core_boost = 0.55;

void fragment() {
	// UV.y = 0.0 at rounded bulbous leading nose, 1.0 at razor-sharp trailing tip
	float t = clamp(UV.y, 0.0, 1.0);
	float ndotv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);

	// Keep bright even at grazing cockpit/chase angles while softly glowing at edges
	float radial_soft = mix(min_radial, 1.0, pow(ndotv, edge_power));

	// Grade from bright neon green at bulbous head to richer emerald along the elongated tail
	vec3 plasma_col = mix(head_color, tail_color, smoothstep(0.05, 0.88, t));

	// Hot central axial luminance inside the bulbous head and upper shaft
	float center_hot = pow(ndotv, 1.8) * (1.0 - smoothstep(0.0, 0.78, t));
	plasma_col += head_color * center_hot * core_boost;

	// Subtle high-frequency tibanna-gas plasma energy shimmer
	float shimmer = 1.0 + shimmer_amount * sin(t * 28.0 - TIME * 44.0 + UV.x * 6.2831853);

	// Clean fade to 0 alpha at the sharp needle tail tip
	float tail_env = 1.0 - smoothstep(tail_fade_start, 1.0, t);
	tail_env = pow(max(tail_env, 0.0), tail_fade_power);

	// Luminous front nose punch
	float nose_boost = 1.0 + 0.45 * (1.0 - smoothstep(0.0, 0.18, t));

	ALBEDO = plasma_col * intensity * shimmer * nose_boost;
	ALPHA = clamp(base_alpha * radial_soft * tail_env, 0.0, 1.0);
}
