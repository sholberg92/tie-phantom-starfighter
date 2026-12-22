shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform sampler2D nebula_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float intensity = 0.62;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float black_floor = 0.003;
uniform float black_softness = 0.014;
uniform float edge_margin = 0.08;

void fragment() {
	vec3 raw_col = texture(nebula_tex, UV).rgb;

	// Strip near-black JPEG compression floor cleanly to exact 0.0
	float peak = max(raw_col.r, max(raw_col.g, raw_col.b));
	float black_mask = smoothstep(black_floor, black_floor + black_softness, peak);
	vec3 clean_col = max(raw_col - vec3(black_floor * 0.85), vec3(0.0)) * black_mask;

	// Smooth elliptical radial vignette fading cleanly to 0.0 inside UV margins (0.08..0.92)
	vec2 centered = (UV - 0.5) * 2.0;
	float ellip_r = length(centered / vec2(0.84, 0.82));
	float radial_fade = 1.0 - smoothstep(0.42, 0.98, ellip_r);

	// Extra rectangular border feather so zero patch edges can ever appear
	float fx = smoothstep(edge_margin, edge_margin + 0.14, UV.x) * smoothstep(edge_margin, edge_margin + 0.14, 1.0 - UV.x);
	float fy = smoothstep(edge_margin, edge_margin + 0.14, UV.y) * smoothstep(edge_margin, edge_margin + 0.14, 1.0 - UV.y);
	float mask = radial_fade * fx * fy;

	// Keep peak output well below glow_hdr_threshold (1.85) to prevent bloom glare
	vec3 out_col = min(clean_col * tint * intensity, vec3(1.15));
	ALBEDO = out_col;
	ALPHA = clamp(mask, 0.0, 1.0);
}
