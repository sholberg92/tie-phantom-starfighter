shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint_color : source_color = vec3(0.86, 0.84, 0.82);
uniform float triplanar_scale = 1.15;
uniform float triplanar_sharpness = 4.0;
uniform float bump_strength = 0.44;
uniform float bump_step = 0.0035;
uniform float cavity_ao_strength = 0.88;
uniform float ridge_wear_strength = 0.24;
uniform float min_roughness = 0.78;
uniform float max_roughness = 0.96;
uniform float min_metallic = 0.06;
uniform float max_metallic = 0.28;

varying vec3 local_pos;
varying vec3 local_norm;
varying vec3 v_norm_x;
varying vec3 v_norm_y;
varying vec3 v_norm_z;

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void vertex() {
	local_pos = VERTEX;
	local_norm = normalize(NORMAL);
	v_norm_x = MODELVIEW_NORMAL_MATRIX * vec3(1.0, 0.0, 0.0);
	v_norm_y = MODELVIEW_NORMAL_MATRIX * vec3(0.0, 1.0, 0.0);
	v_norm_z = MODELVIEW_NORMAL_MATRIX * vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec3 n_local = normalize(local_norm);
	vec3 blend = pow(max(abs(n_local), vec3(0.0001)), vec3(triplanar_sharpness));
	blend /= max(blend.x + blend.y + blend.z, 0.0001);

	vec2 uv_x = local_pos.zy * triplanar_scale;
	vec2 uv_y = local_pos.xz * triplanar_scale;
	vec2 uv_z = local_pos.xy * triplanar_scale;

	vec3 col_x = texture(rock_tex, uv_x).rgb;
	vec3 col_y = texture(rock_tex, uv_y).rgb;
	vec3 col_z = texture(rock_tex, uv_z).rgb;

	// Multi-tap finite-difference micro-bump gradient from rock luminance
	float hx = luma(col_x);
	float hx_u = luma(texture(rock_tex, uv_x + vec2(bump_step, 0.0)).rgb);
	float hx_v = luma(texture(rock_tex, uv_x + vec2(0.0, bump_step)).rgb);
	vec3 grad_x = vec3(0.0, hx_v - hx, hx_u - hx);

	float hy = luma(col_y);
	float hy_u = luma(texture(rock_tex, uv_y + vec2(bump_step, 0.0)).rgb);
	float hy_v = luma(texture(rock_tex, uv_y + vec2(0.0, bump_step)).rgb);
	vec3 grad_y = vec3(hy_u - hy, 0.0, hy_v - hy);

	float hz = luma(col_z);
	float hz_u = luma(texture(rock_tex, uv_z + vec2(bump_step, 0.0)).rgb);
	float hz_v = luma(texture(rock_tex, uv_z + vec2(0.0, bump_step)).rgb);
	vec3 grad_z = vec3(hz_u - hz, hz_v - hz, 0.0);

	vec3 local_grad = grad_x * blend.x + grad_y * blend.y + grad_z * blend.z;
	vec3 tangent_grad = local_grad - n_local * dot(local_grad, n_local);

	// Transform tangential micro-bump slope cleanly into view space
	vec3 view_n = normalize(NORMAL);
	vec3 view_grad = v_norm_x * tangent_grad.x + v_norm_y * tangent_grad.y + v_norm_z * tangent_grad.z;
	view_grad -= view_n * dot(view_grad, view_n);
	NORMAL = normalize(view_n - view_grad * (bump_strength * 3.4));

	// Combine triplanar rock albedo with mineral tint, crater cavity AO, and ridge wear
	vec3 rock_albedo = col_x * blend.x + col_y * blend.y + col_z * blend.z;
	float rock_lum = luma(rock_albedo);

	float cavity_ao = mix(1.0, clamp(COLOR.r, 0.45, 1.0), cavity_ao_strength);
	float ridge_wear = clamp(COLOR.g, 0.0, 1.0) * ridge_wear_strength;

	vec3 final_col = rock_albedo * tint_color;
	final_col = mix(final_col, final_col * 1.24 + vec3(0.025, 0.026, 0.030), ridge_wear);
	float micro_ao = mix(0.76, 1.08, smoothstep(0.06, 0.42, rock_lum));
	ALBEDO = clamp(final_col * cavity_ao * micro_ao, vec3(0.012), vec3(0.72));

	// Subtle iron-nickel mineral specular glints on bright flecks & exposed crater rims
	float mineral_fleck = smoothstep(0.22, 0.48, rock_lum);
	float glint_mask = clamp(mineral_fleck * 0.80 + ridge_wear * 0.45, 0.0, 1.0) * cavity_ao;
	METALLIC = mix(min_metallic, max_metallic, glint_mask);
	ROUGHNESS = mix(max_roughness, min_roughness, glint_mask);
	SPECULAR = mix(0.30, 0.54, glint_mask);
	AO = cavity_ao;
	AO_LIGHT_AFFECT = 0.35;
}
