shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx;

// 《麦穗与爱情》V3 3D 厚涂印象派笔触卡片壳层 Shader（MultiMesh 散布于坡脊/草缘/花野，打破光滑几何剪影）
// 特点：零投射阴影（防碎黑影）+ 程序油画刷头毛糙 Alpha + 10fps 轻风呼吸 + 印象派分色与色相偏移阴影
uniform sampler2D gouache_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform vec3 season_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 shadow_tint : source_color = vec3(0.46, 0.52, 0.82);
uniform vec3 warm_lit_tint : source_color = vec3(1.14, 1.08, 0.92);
uniform float wind_strength : hint_range(0.0, 0.25) = 0.045;
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 snow_color : source_color = vec3(0.95, 0.96, 0.99);

varying vec3 v_col;
varying vec3 v_wpos;
varying float v_seed;

void vertex() {
	v_col = COLOR.rgb;
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_seed = fract(sin(dot(wpos.xz, vec2(12.9898, 78.233))) * 43758.5453);

	// 10fps 轻阶梯微风律动（像原画里的厚涂花草笔触随风轻摇）
	float t_step = floor(TIME * 10.0) / 10.0;
	float h_t = clamp(1.0 - UV.y, 0.0, 1.0);
	float sway = sin(t_step * 2.2 + wpos.x * 0.45 + wpos.z * 0.35 + v_seed * 6.28) * wind_strength * h_t * h_t;
	VERTEX.x += sway;
	VERTEX.z += sway * 0.45;
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// 细长手绘草叶/油画刷毛条带轮廓（收尖锋利、纵向刷丝肌理，告别圆鼓鼓棉球感）
	vec2 p = UV * 2.0 - 1.0;
	float h_t = clamp(1.0 - UV.y, 0.0, 1.0);
	float tex_n = texture(gouache_tex, UV * vec2(1.8, 1.4) + vec2(v_seed, v_seed * 0.7)).r;
	float bristle = sin(UV.x * 20.0 + v_seed * 19.0) * 0.08 + (tex_n - 0.5) * 0.24;
	// 底部扎根稳、中上部收尖成画笔锋
	float width_prof = mix(0.86, 0.14, pow(h_t, 1.35));
	float edge_d = abs(p.x) / max(width_prof, 0.08) + bristle;
	float tip_fade = smoothstep(1.0, 0.86, h_t);
	float alpha_mask = (1.0 - smoothstep(0.72, 1.02, edge_d)) * tip_fade;

	ALPHA = alpha_mask;
	ALPHA_SCISSOR_THRESHOLD = 0.46;

	// 底部深接触 AO 自然融入草坡 + 顶部阳光温暖笔锋
	float ao = mix(0.68, 1.06, smoothstep(0.0, 0.62, h_t));
	vec3 base = v_col * season_tint * mix(0.88, 1.12, tex_n) * ao;
	base = mix(base, snow_color, snow_amount);

	ALBEDO = base;
	METALLIC = 0.0;
	ROUGHNESS = 0.93;
	SPECULAR = 0.03;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		float ndl_local = clamp(dot(NORMAL, LIGHT) * 0.5 + 0.5, 0.0, 1.0);
		DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ndl_local * ATTENUATION * 0.82;
	} else {
		float ndl = dot(NORMAL, LIGHT);
		float lit_t = smoothstep(-0.22, 0.30, ndl) * mix(0.38, 1.0, ATTENUATION);
		float al_luma = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
		vec3 hue_sh = mix(ALBEDO * shadow_tint * 1.18, shadow_tint * (0.42 + al_luma * 0.74), 0.36);
		vec3 lit_col = ALBEDO * warm_lit_tint;
		// 卡片顶缘阳光透射暖光
		vec3 trans = ALBEDO * vec3(1.18, 1.08, 0.74) * 0.24 * lit_t * (1.0 - snow_amount * 0.7);
		DIFFUSE_LIGHT += (mix(hue_sh, lit_col, lit_t) * 0.70 + trans) * LIGHT_COLOR;
	}
}
