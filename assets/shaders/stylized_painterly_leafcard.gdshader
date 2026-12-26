shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx;

// 《麦穗与爱情》V3 平衡印象派层叠叶簇 Shader（色相偏移阴影 + 分色跳色叶簇 + 暖金背光透射）
uniform sampler2D leaf_card_tex : source_color, filter_linear_mipmap, repeat_disable;

uniform float wind_strength : hint_range(0.0, 0.35) = 0.042;
uniform float wind_speed : hint_range(0.0, 4.0) = 1.45;
uniform float wind_scale : hint_range(0.05, 1.5) = 0.28;
uniform float sway_height_ref : hint_range(0.2, 6.0) = 5.4;
uniform float backlight_amount : hint_range(0.0, 0.9) = 0.52;
uniform float alpha_cutoff : hint_range(0.1, 0.8) = 0.44;

uniform vec3 season_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 shadow_tint : source_color = vec3(0.46, 0.52, 0.82);
uniform vec3 warm_lit_tint : source_color = vec3(1.13, 1.07, 0.92);
uniform vec3 snow_color : source_color = vec3(0.95, 0.96, 0.99);
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_col;
varying vec3 v_world_nrm;
varying float v_dab_val;
varying float v_hue_shift;

void vertex() {
	v_col = COLOR.rgb;
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// 按世界坐标赋予叶簇柔和印象派暖/冷微跳色（同片树冠更有手绘笔触活力）
	v_hue_shift = sin(wpos.x * 0.47 + wpos.z * 0.39 + wpos.y * 0.71) * 0.5 + 0.5;
	float h_t = clamp(VERTEX.y / max(0.1, sway_height_ref), 0.0, 1.0);
	float sway_mask = pow(h_t, 1.55);
	float phase = TIME * wind_speed + wpos.x * wind_scale + wpos.z * wind_scale * 0.85;
	float gust = sin(phase) + 0.35 * sin(phase * 2.13 + wpos.z * 0.2);
	float flutter = sin(TIME * 2.5 + wpos.x * 1.9 + wpos.y * 1.5) * 0.016;
	VERTEX.x += (gust * wind_strength + flutter) * sway_mask;
	VERTEX.z += (cos(phase * 0.82) * wind_strength * 0.55 + flutter * 0.6) * sway_mask;
}

void fragment() {
	vec4 tex = texture(leaf_card_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;

	v_dab_val = tex.g;
	vec3 base = v_col * tex.rgb * season_tint * 1.14;
	// 平衡印象派分色：受光侧偏暖金鹅黄、背侧微偏清青绿
	vec3 hue_var = mix(vec3(0.93, 1.01, 1.06), vec3(1.10, 1.04, 0.88), v_hue_shift);
	base *= mix(vec3(1.0), hue_var, 1.0 - snow_amount * 0.8);

	float top_snow = smoothstep(0.24, 0.68, v_world_nrm.y + (tex.r - 0.80) * 0.50) * snow_amount;
	ALBEDO = mix(base, snow_color, top_snow);
	METALLIC = 0.0;
	ROUGHNESS = 0.92;
	SPECULAR = 0.05;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		float ndl_local = clamp(dot(NORMAL, LIGHT) * 0.5 + 0.5, 0.0, 1.0);
		DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ndl_local * ATTENUATION * 0.85;
	} else {
		float ndl = dot(NORMAL, LIGHT);
		float brush_mod = (v_dab_val - 0.82) * 0.85;
		float lit_t = smoothstep(-0.14, 0.26, ndl + brush_mod) * mix(0.34, 1.0, ATTENUATION);
		float wrap = clamp(ndl * 0.42 + 0.58, 0.0, 1.0);

		float al_luma = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
		vec3 hue_sh = mix(ALBEDO * shadow_tint * 1.18, shadow_tint * (0.36 + al_luma * 0.72), 0.36);
		vec3 sh_col = mix(hue_sh * 0.84, hue_sh * 1.14, wrap);
		vec3 lit_col = ALBEDO * warm_lit_tint;

		float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
		float sun_side = smoothstep(-0.20, 0.44, ndl);
		float glow = (rim * 0.54 + sun_side * 0.34) * backlight_amount * (1.0 - snow_amount * 0.65) * mix(0.42, 1.0, ATTENUATION);
		vec3 trans_col = ALBEDO * vec3(1.22, 1.12, 0.76) * glow * 0.42;

		DIFFUSE_LIGHT += (mix(sh_col, lit_col, lit_t) * 0.68 + trans_col) * LIGHT_COLOR;
	}
}
