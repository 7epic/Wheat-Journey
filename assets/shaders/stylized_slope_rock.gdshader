shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

// 《麦穗与爱情》手绘风化坡岩专用着色器
// 彻底去除岩石 GLB 顶点色中刺眼的鲜绿假苔盖，统一为与土坡/四季自然相融的暖灰砂岩水粉质感 + 底部微沾坡土过渡

uniform sampler2D gouache_detail_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform float roughness_val : hint_range(0.5, 1.0) = 0.94;
uniform float brush_scale : hint_range(0.05, 2.0) = 0.42;
uniform float brush_strength : hint_range(0.0, 0.5) = 0.24;

uniform vec3 rock_base_col  : source_color = vec3(0.56, 0.52, 0.45);
uniform vec3 rock_light_col : source_color = vec3(0.75, 0.69, 0.59);
uniform vec3 earth_dust_col : source_color = vec3(0.74, 0.63, 0.46);
uniform vec3 lichen_col     : source_color = vec3(0.56, 0.58, 0.44);
uniform float lichen_strength : hint_range(0.0, 0.25) = 0.05;

uniform vec3 season_tint    : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 shadow_tint    : source_color = vec3(0.46, 0.52, 0.82);
uniform vec3 warm_lit_tint  : source_color = vec3(1.10, 1.05, 0.94);
uniform vec3 snow_color     : source_color = vec3(0.95, 0.96, 0.99);
uniform float snow_amount   : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_shadow_strength : hint_range(0.0, 0.55) = 0.20;
uniform vec2 cloud_shadow_vel = vec2(0.0085, 0.0042);

varying vec3 v_col;
varying float v_local_y;
varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying float v_brush;
varying float v_cloud_shadow;
varying float v_patch_var;

void vertex() {
	v_col = COLOR.rgb;
	v_local_y = VERTEX.y;
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_pos = wpos;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_patch_var = sin(wpos.x * 0.29 + wpos.z * 0.37) * 0.5 + 0.5;
}

void fragment() {
	vec3 n = normalize(v_world_nrm);
	vec3 nabs = abs(n);
	vec2 uv_p = (nabs.y > 0.55) ? v_world_pos.xz : ((nabs.x > nabs.z) ? v_world_pos.zy : v_world_pos.xy);
	vec4 g = texture(gouache_detail_tex, uv_p * brush_scale);
	vec4 g_macro = texture(gouache_detail_tex, v_world_pos.xz * 0.14 + vec2(0.19, 0.41));
	v_brush = g.r;

	float t_step = floor(TIME * 8.0) / 8.0;
	vec2 cloud_uv = v_world_pos.xz * 0.011 - t_step * cloud_shadow_vel;
	float c_n1 = texture(gouache_detail_tex, cloud_uv).b;
	float c_n2 = texture(gouache_detail_tex, cloud_uv * 0.53 + vec2(0.37, 0.61)).r;
	v_cloud_shadow = smoothstep(0.46, 0.76, c_n1 * 0.62 + c_n2 * 0.38) * cloud_shadow_strength;

	// 1. 剥离原始顶点色中突兀的鲜绿假苔盖，仅保留自然的岩面明暗起伏
	float v_luma = dot(v_col, vec3(0.34, 0.50, 0.16));
	float green_excess = clamp((v_col.g - max(v_col.r, v_col.b)) * 6.0, 0.0, 1.0);
	vec3 neutral_vc = vec3(v_luma * 1.04, v_luma * 0.99, v_luma * 0.90);
	vec3 cleaned_vc = mix(v_col, neutral_vc, clamp(0.68 + green_excess * 0.32, 0.0, 1.0));

	// 2. 手绘风化暖砂岩基底：朝上受风面略浅暖，侧面自然沉淀灰褐与微细肌理
	float tone_t = clamp(smoothstep(0.10, 0.36, v_luma) * 0.55 + clamp(n.y, 0.0, 1.0) * 0.35 + (g_macro.r - 0.5) * 0.25, 0.0, 1.0);
	vec3 stone_c = mix(rock_base_col, rock_light_col, tone_t);
	stone_c = mix(stone_c, cleaned_vc * 2.15, 0.18);
	stone_c *= mix(vec3(0.95, 0.96, 0.98), vec3(1.06, 1.01, 0.93), v_patch_var);
	stone_c *= 1.0 + (g.r - 0.5) * brush_strength + (g.a - 0.5) * 0.05;

	// 3. 极克制的斑驳灰橄榄微地衣（低饱和、碎斑状，绝不形成绿油油的大帽盖）
	float lichen_mask = smoothstep(0.58, 0.86, g.g * 0.55 + g_macro.b * 0.45) * smoothstep(0.45, 0.85, n.y) * (1.0 - snow_amount * 0.9);
	stone_c = mix(stone_c, lichen_col, lichen_mask * lichen_strength);

	// 4. 贴地根部轻沾周围坡土色，让岩块自然长入土坡而非硬贴表面
	float base_dust = (1.0 - smoothstep(0.02, 0.42, v_local_y)) * (1.0 - snow_amount * 0.85);
	stone_c = mix(stone_c, earth_dust_col * (0.90 + 0.18 * g.r), base_dust * 0.34);

	stone_c *= season_tint;
	float top_snow = smoothstep(0.28, 0.72, n.y + (g.r - 0.5) * 0.20) * snow_amount;
	ALBEDO = clamp(mix(stone_c, snow_color, top_snow), vec3(0.0), vec3(1.0));
	METALLIC = 0.0;
	ROUGHNESS = roughness_val;
	SPECULAR = 0.06;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		float ndl_local = clamp(dot(NORMAL, LIGHT) * 0.5 + 0.5, 0.0, 1.0);
		DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ndl_local * ATTENUATION * 0.80;
	} else {
		float ndl = dot(NORMAL, LIGHT);
		float brush_mod = (v_brush - 0.5) * 0.20;
		float lit_t = smoothstep(-0.12, 0.28, ndl + brush_mod) * mix(0.36, 1.0, ATTENUATION) * (1.0 - v_cloud_shadow);
		float wrap = clamp(ndl * 0.44 + 0.56, 0.0, 1.0);

		float al_luma = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
		vec3 hue_sh = mix(ALBEDO * shadow_tint * 1.16, shadow_tint * (0.34 + al_luma * 0.70), 0.32);
		vec3 sh_col = mix(hue_sh * 0.86, hue_sh * 1.12, wrap);
		vec3 lit_col = ALBEDO * warm_lit_tint;

		DIFFUSE_LIGHT += mix(sh_col, lit_col, lit_t) * 0.70 * LIGHT_COLOR;
	}
}
