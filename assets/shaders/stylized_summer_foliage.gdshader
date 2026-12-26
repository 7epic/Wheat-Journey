shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx;

// 《麦穗与爱情》V3 平衡印象派麦浪/草丛/野花/岩石共享 Shader（色相偏移阴影 + 阵风金浪 + 分色跳色）
uniform sampler2D gouache_detail_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform float wind_strength : hint_range(0.0, 0.35) = 0.065;
uniform float wind_speed : hint_range(0.0, 4.0) = 1.45;
uniform float wind_scale : hint_range(0.05, 1.5) = 0.28;
uniform float sway_height_ref : hint_range(0.2, 6.0) = 1.0;
uniform float root_ao_strength : hint_range(0.0, 0.5) = 0.26;
uniform float backlight_amount : hint_range(0.0, 0.8) = 0.38;
uniform float roughness_val : hint_range(0.5, 1.0) = 0.92;
uniform float brush_scale : hint_range(0.02, 2.0) = 0.22;
uniform float brush_strength : hint_range(0.0, 0.5) = 0.24;

uniform vec3 season_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 shadow_tint : source_color = vec3(0.46, 0.52, 0.82);
uniform vec3 warm_lit_tint : source_color = vec3(1.12, 1.06, 0.92);
uniform vec3 snow_color : source_color = vec3(0.95, 0.96, 0.99);
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_shadow_strength : hint_range(0.0, 0.55) = 0.22;
uniform vec2 cloud_shadow_vel = vec2(0.0085, 0.0042);
uniform float wave_sheen_strength : hint_range(0.0, 0.6) = 0.34;

varying vec3 v_col;
varying float v_height_t;
varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying float v_brush;
varying float v_gust_crest;
varying float v_cloud_shadow;
varying float v_patch_hue;

void vertex() {
	v_col = COLOR.rgb;
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_patch_hue = sin(wpos.x * 0.37 - wpos.z * 0.43) * 0.5 + 0.5;
	float h_t = clamp(VERTEX.y / max(0.1, sway_height_ref), 0.0, 1.0);
	v_height_t = h_t;

	float sway_mask = pow(h_t, 1.55);
	float macro_wave = sin(TIME * (wind_speed * 0.52) - wpos.x * 0.14 - wpos.z * 0.11);
	float gust_env = 0.65 + 0.55 * smoothstep(-0.2, 0.85, macro_wave);
	v_gust_crest = smoothstep(0.12, 0.92, macro_wave) * sway_mask;

	float phase = TIME * wind_speed + wpos.x * wind_scale + wpos.z * wind_scale * 0.85;
	float gust = (sin(phase) + 0.35 * sin(phase * 2.13 + wpos.z * 0.2)) * gust_env;
	VERTEX.x += gust * wind_strength * sway_mask;
	VERTEX.z += cos(phase * 0.82) * wind_strength * 0.55 * sway_mask * gust_env;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 nabs = abs(v_world_nrm);
	vec2 uv_p = (nabs.y > 0.55) ? v_world_pos.xz : ((nabs.x > nabs.z) ? v_world_pos.zy : v_world_pos.xy);
	vec4 g = texture(gouache_detail_tex, uv_p * brush_scale);
	v_brush = g.r;

	float t_step = floor(TIME * 8.0) / 8.0;
	vec2 cloud_uv = v_world_pos.xz * 0.011 - t_step * cloud_shadow_vel;
	float c_n1 = texture(gouache_detail_tex, cloud_uv).b;
	float c_n2 = texture(gouache_detail_tex, cloud_uv * 0.53 + vec2(0.37, 0.61)).r;
	v_cloud_shadow = smoothstep(0.46, 0.76, c_n1 * 0.62 + c_n2 * 0.38) * cloud_shadow_strength;

	// 加强草丛/野花根部接触 AO，消除“插在草皮上的纸片”悬浮感
	float ao = mix(1.0 - root_ao_strength, 1.04, smoothstep(0.0, 0.46, v_height_t));
	vec3 base = v_col * season_tint;
	vec3 hue_var = mix(vec3(0.94, 1.01, 1.06), vec3(1.09, 1.04, 0.88), v_patch_hue);
	base *= mix(vec3(1.0), hue_var, 1.0 - snow_amount * 0.8);
	base *= 1.0 + (g.r - 0.5) * brush_strength + (g.a - 0.5) * 0.04;

	float top_snow = smoothstep(0.24, 0.68, v_world_nrm.y + (g.r - 0.5) * 0.20) * snow_amount;
	ALBEDO = mix(base, snow_color, top_snow) * ao;
	METALLIC = 0.0;
	ROUGHNESS = roughness_val;
	SPECULAR = 0.06;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		float ndl_local = clamp(dot(NORMAL, LIGHT) * 0.5 + 0.5, 0.0, 1.0);
		DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ndl_local * ATTENUATION * 0.85;
	} else {
		float ndl = dot(NORMAL, LIGHT);
		float brush_mod = (v_brush - 0.5) * 0.24;
		float lit_t = smoothstep(-0.14, 0.26, ndl + brush_mod) * mix(0.34, 1.0, ATTENUATION) * (1.0 - v_cloud_shadow);
		float wrap = clamp(ndl * 0.42 + 0.58, 0.0, 1.0);

		float al_luma = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
		vec3 hue_sh = mix(ALBEDO * shadow_tint * 1.18, shadow_tint * (0.36 + al_luma * 0.72), 0.34);
		vec3 sh_col = mix(hue_sh * 0.84, hue_sh * 1.14, wrap);
		vec3 lit_col = ALBEDO * warm_lit_tint;

		float view_back = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 2.2);
		float trans_mask = (0.34 + 0.58 * view_back) * backlight_amount * (1.0 - snow_amount * 0.65) * mix(0.42, 1.0, ATTENUATION) * (1.0 - v_cloud_shadow * 0.75);
		vec3 glow_warm = ALBEDO * vec3(1.20, 1.10, 0.78) * trans_mask * 0.40;

		float sheen = v_gust_crest * wave_sheen_strength * (1.0 - snow_amount * 0.8) * mix(0.3, 1.0, ATTENUATION) * (1.0 - v_cloud_shadow);
		vec3 wave_gold = vec3(1.18, 1.06, 0.72) * ALBEDO * sheen;

		DIFFUSE_LIGHT += (mix(sh_col, lit_col, lit_t) * 0.68 + glow_warm + wave_gold) * LIGHT_COLOR;
	}
}
