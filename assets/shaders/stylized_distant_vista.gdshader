shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx, fog_disabled;

// 《麦穗与爱情》方案 A 专用远景地标水粉 Shader（雪峰 / 古石拱桥 / 半山远镇 / 帆船 / 热气球 / 远脊风车）
// 显式禁用引擎重复深度雾（fog_disabled），由单套可控水彩空气透视统一驱动，彻底消除白曝过亮，
// 保持宫崎骏/莫奈式的暖阳受光面 + 群青钴蓝冷影面与清透蓝紫远景纵深！
uniform sampler2D detail_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform vec3 base_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 shadow_tint : source_color = vec3(0.36, 0.48, 0.78);
uniform vec3 warm_lit_tint : source_color = vec3(1.04, 0.99, 0.90);
uniform vec3 horizon_haze_col : source_color = vec3(0.66, 0.78, 0.94);

uniform float triplanar_scale : hint_range(0.005, 2.0) = 0.045;
uniform float detail_strength : hint_range(0.0, 0.5) = 0.22;
uniform float air_fade : hint_range(0.0, 0.85) = 0.20;
uniform float valley_mist_height : hint_range(-20.0, 40.0) = 3.0;
uniform float valley_mist_strength : hint_range(0.0, 0.65) = 0.22;
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shade_contrast : hint_range(0.2, 1.0) = 0.72;
uniform float twilight_warmth : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_wpos;
varying vec3 v_wnrm;
varying vec3 v_col;
varying float v_brush;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_col = COLOR.rgb;
}

void fragment() {
	vec3 nabs = abs(v_wnrm);
	vec2 uv_p = (nabs.y > 0.62) ? v_wpos.xz : ((nabs.x > nabs.z) ? v_wpos.zy : v_wpos.xy);
	vec4 d1 = texture(detail_tex, uv_p * triplanar_scale);
	vec4 d2 = texture(detail_tex, uv_p * triplanar_scale * 0.37 + vec2(0.31, 0.19));
	v_brush = d1.r * 0.65 + d2.r * 0.35;

	vec3 col = v_col * base_tint;
	col *= 1.0 + (v_brush - 0.5) * detail_strength;

	// 冬季给建筑屋顶/石桥/山坡上表面覆以克制清透积雪（控亮度防死白）
	float top_snow = smoothstep(0.42, 0.78, v_wnrm.y + (v_brush - 0.5) * 0.18) * snow_amount;
	col = mix(col, vec3(0.84, 0.89, 0.96), top_snow);

	ALBEDO = col;
	METALLIC = 0.0;
	ROUGHNESS = 0.94;
	SPECULAR = 0.03;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float ndl = dot(NORMAL, LIGHT);
		float brush_mod = (v_brush - 0.5) * 0.20;
		float lit_t = smoothstep(-0.12, 0.28, ndl + brush_mod);
		float wrap = clamp(ndl * 0.45 + 0.55, 0.0, 1.0);

		// 控曝暖受光面（绝不冲爆过白！）+ 丰润群青/钴蓝冷影面
		vec3 lit_col = ALBEDO * warm_lit_tint * 0.90;
		float al_luma = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
		vec3 cool_shadow_base = mix(ALBEDO * shadow_tint * 0.98, shadow_tint * (0.28 + al_luma * 0.64), 0.52);
		vec3 sh_col = mix(cool_shadow_base * 0.82, cool_shadow_base * 1.06, wrap);

		vec3 shaded = mix(sh_col, lit_col, mix(1.0 - shade_contrast, 1.0, lit_t));

		// 空气透视：向浓郁天青蓝灰（暮色时偏暖杏薰衣草）柔和收拢，绝不冲成惨白牛奶雾
		vec3 rich_haze = mix(horizon_haze_col * vec3(0.84, 0.89, 0.98), vec3(0.54, 0.68, 0.90), 0.30);
		rich_haze = mix(rich_haze, vec3(0.86, 0.68, 0.62), twilight_warmth * 0.52);

		float low_mist = smoothstep(valley_mist_height, valley_mist_height - 14.0, v_wpos.y) * valley_mist_strength;
		float fade = clamp(air_fade + low_mist * (1.0 - air_fade), 0.0, 0.72);
		vec3 final_col = mix(shaded, rich_haze, fade);

		// 以受控光照增益输出（抵消 sky ambient 叠加，保证 2K 实机绝不过曝）
		DIFFUSE_LIGHT += final_col * LIGHT_COLOR * 0.54;
	}
}
