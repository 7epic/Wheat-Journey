shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx, fog_disabled, ambient_light_disabled;

// 《麦穗与爱情》V6 “近明远朦”真实绘本水粉四层山川 Shader
// 彻底解决“该明显不明显、该朦胧不朦胧、远山像假三角贴纸”：
// 1) 近山(Tier 1, haze≈0.04)：实打实的厚涂油画笔触(impasto_tex + detail_tex)！清晰暖橄榄绿草坡、深松林冠簇、
//    向阳赭岩切面与细碎暖色点彩，与近景麦田草坡无缝衔接、清晰生动，绝非脏黑紫泥块！
// 2) 中山(Tier 2, haze≈0.28)：清晰地质断层山脊与树枝状冲沟，林线自然过渡到青灰层岩，暗面通透青黛不发黑，山脚浮轻雾。
// 3) 远山(Tier 3, haze≈0.58) & 极远雪山(Tier 4, haze≈0.76)：
//    遵循真实瑞利大气散射（暗部快速抬亮融入天空地平线亮蓝雾气、细节笔触随距离自然柔化为通透水彩晕染！），
//    雪迹不再是横切三角的“假奶油顶”，而是沿真实缓坡肩台与斜向冲刷冰槽自然攀附的细碎雪脉！

uniform sampler2D detail_tex  : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D impasto_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform vec3 forest_lit_col    : source_color = vec3(0.58, 0.80, 0.34);
uniform vec3 forest_deep_col   : source_color = vec3(0.24, 0.56, 0.42);
uniform vec3 meadow_accent_col : source_color = vec3(0.84, 0.84, 0.36);
uniform vec3 rock_lit_col      : source_color = vec3(0.72, 0.68, 0.64);
uniform vec3 rock_shadow_col   : source_color = vec3(0.42, 0.50, 0.68);
uniform vec3 snow_lit_col      : source_color = vec3(0.98, 0.97, 0.94);
uniform vec3 snow_shadow_col   : source_color = vec3(0.68, 0.78, 0.94);

uniform vec3 shadow_tint       : source_color = vec3(0.32, 0.50, 0.76);
uniform vec3 warm_lit_tint     : source_color = vec3(1.06, 1.01, 0.92);
// 真实大气瑞利空气光（明亮通透的天际淡蓝/暮粉，让远山暗面自然抬亮变朦胧，绝非浑浊灰黑！）
uniform vec3 sky_haze_col      : source_color = vec3(0.72, 0.85, 0.97);
uniform vec3 valley_mist_col   : source_color = vec3(0.84, 0.92, 0.99);

uniform float treeline_h           : hint_range(0.0, 1.3)  = 0.72;
uniform float haze_factor          : hint_range(0.0, 0.90) = 0.06; // 0.04=近山极清, 0.30=中山清朗, 0.58=远山朦胧, 0.76=极远水彩空灵！
uniform float detail_clarity       : hint_range(0.0, 1.0)  = 1.00; // 近山=1.0 满笔触细节 -> 远山=0.18 柔和水彩面
uniform float mist_top_y           : hint_range(-15.0, 48.0) = 10.0;
uniform float mist_bot_y           : hint_range(-30.0, 35.0) = -6.0;
uniform float valley_mist_strength : hint_range(0.0, 0.88) = 0.25;
uniform float ridge_contrast       : hint_range(0.25, 1.0) = 0.78;
uniform float snow_boost           : hint_range(0.0, 1.0)  = 0.0;
uniform float alpine_snow_gain     : hint_range(0.0, 1.4)  = 0.0;
uniform float triplanar_scale      : hint_range(0.005, 0.25) = 0.042;
uniform float twilight_warmth      : hint_range(0.0, 1.0)  = 0.0;

// 全部由 vertex() 写入，fragment() 与 light() 只读（100% D3D12 安全）
varying vec3 v_wpos;
varying vec3 v_wnrm;
varying vec3 v_geo; // r=h_norm, g=cliff_steep, b=ridge_vs_gully

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_geo = COLOR.rgb;
}

void fragment() {
	float h_norm      = v_geo.r;
	float cliff_steep = v_geo.g;
	float rvg         = v_geo.b; // 0=冲刷深沟/冰槽, 1=凸起岩脊

	vec3 nabs = abs(v_wnrm);
	vec2 uv_p = (nabs.y > 0.68) ? v_wpos.xz : ((nabs.x > nabs.z) ? v_wpos.zy : v_wpos.xy);
	// 近山高频清晰油画笔触 + 宽大水粉块面；远山随 detail_clarity 自动退去细噪，呈现水彩空气感！
	vec4 imp_hi = texture(impasto_tex, uv_p * triplanar_scale * 2.2);
	vec4 d_broad = texture(detail_tex, uv_p * triplanar_scale * 0.65 + vec2(0.19, 0.37));
	float fine_stroke = mix(0.5, imp_hi.r * 0.62 + imp_hi.g * 0.38, detail_clarity);
	float broad_wash  = d_broad.r * 0.65 + d_broad.b * 0.35;
	float brush = mix(broad_wash, fine_stroke * 0.58 + broad_wash * 0.42, detail_clarity);

	// 1) 林坡与暖阳草甸斑块（近山清晰可见明暗松林簇、阳光金绿草坡与手绘厚涂油画笔触点彩，呼应参考图2！）
	float meadow_patch = smoothstep(0.36, 0.74, broad_wash * 0.58 + (1.0 - cliff_steep) * 0.48) * smoothstep(0.68, 0.20, cliff_steep);
	float canopy_dab = smoothstep(0.20, 0.78, fine_stroke * 0.62 + rvg * 0.28 + h_norm * 0.16);
	vec3 forest_col = mix(forest_deep_col, forest_lit_col, canopy_dab);
	forest_col = mix(forest_col, meadow_accent_col, meadow_patch * 0.52 * detail_clarity);
	// 近山厚涂明暗笔触纹理鲜明生动（看得清草木画笔感！），远山随 detail_clarity 自然平顺化为水彩晕染
	float stroke_contrast = mix(0.05, 0.24, detail_clarity);
	forest_col *= mix(1.0 - stroke_contrast, 1.0 + stroke_contrast, smoothstep(0.18, 0.82, brush));

	// 2) 地质陡崖与裸露层岩（仅在林线以上或真正陡峭断崖才露岩，避免把近/中景绿山全涂成土黄色！）
	float strata = sin(v_wpos.y * 0.42 + v_wpos.x * 0.045 + broad_wash * 3.0) * 0.5 + 0.5;
	vec3 rock_col = mix(rock_shadow_col, rock_lit_col, smoothstep(0.24, 0.78, rvg * 0.52 + strata * 0.30 + broad_wash * 0.24));
	rock_col *= mix(0.88, 1.12, broad_wash);

	float tree_edge = smoothstep(treeline_h - 0.15, treeline_h + 0.15, h_norm + (broad_wash - 0.5) * 0.20);
	float cliff_rock = smoothstep(0.58, 0.88, cliff_steep + (broad_wash - 0.5) * 0.14) * smoothstep(0.18, 0.50, h_norm);
	float rock_mix = clamp(max(tree_edge, cliff_rock * 0.82), 0.0, 1.0);

	vec3 base_col = mix(forest_col, rock_col, rock_mix);
	// 沟谷自然微暗、主脊微亮，形成真实的山体立体骨架
	base_col *= mix(0.86, 1.10, clamp(rvg * 0.72 + (1.0 - cliff_steep) * 0.28, 0.0, 1.0));

	// 3) 真实地质雪脉与冰川雪槽（绝非横切山头的假奶油尖！
	//    积雪只落在：a) 较平缓的高山肩台/围谷 (1 - cliff_steep)；b) 树枝状冲刷凹槽 (1 - rvg) 内；
	//    而陡峭岩壁 (cliff_steep > 0.62) 即使直抵最高峰顶也裸露苍青岩骨！）
	float alpine_sn = 0.0;
	if (alpine_snow_gain > 0.01) {
		float elev_ok = smoothstep(0.36, 0.72, h_norm + (broad_wash - 0.5) * 0.18);
		float shelf_hold = smoothstep(0.76, 0.28, cliff_steep + (broad_wash - 0.5) * 0.14);
		float couloir_hold = smoothstep(0.58, 0.18, rvg) * smoothstep(0.26, 0.54, h_norm) * 0.90;
		float sheer_drop = smoothstep(0.64, 0.90, cliff_steep);
		alpine_sn = clamp((elev_ok * shelf_hold * 0.95 + couloir_hold * (1.0 - sheer_drop * 0.45)) * (1.0 - sheer_drop * 0.55), 0.0, 1.0) * alpine_snow_gain;
		alpine_sn = smoothstep(0.20, 0.72, alpine_sn);
	}

	float winter_sn = 0.0;
	if (snow_boost > 0.01) {
		float w_hold = smoothstep(0.68, 0.24, cliff_steep + (broad_wash - 0.5) * 0.18);
		winter_sn = w_hold * smoothstep(0.08, 0.44, h_norm) * snow_boost;
	}
	float snow_w = clamp(max(alpine_sn, winter_sn), 0.0, 1.0);
	vec3 snow_base = mix(snow_shadow_col, snow_lit_col, smoothstep(0.25, 0.80, broad_wash * 0.55 + rvg * 0.45));

	ALBEDO = mix(base_col, snow_base, snow_w);
	METALLIC = 0.0;
	ROUGHNESS = clamp(0.95 - snow_w * 0.50, 0.42, 0.96);
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float snow_w = clamp((0.95 - ROUGHNESS) * 2.0, 0.0, 1.0);
		float cliff_steep = v_geo.g;
		float rvg = v_geo.b;

		// 融合真实太阳光与斜向雕塑侧光（保持自然统一的光照方向与清晰脊线转折）
		vec3 side_key = normalize(vec3(0.72, 0.42, 0.55));
		float ndl_real = dot(NORMAL, LIGHT);
		float ndl_side = dot(v_wnrm, side_key);
		float ndl = mix(ndl_real, ndl_side, 0.66);

		// 近山笔触明暗交界利落；远山过渡随 haze_factor 自然柔化，绝不死硬贴纸！
		float edge_soft = mix(0.16, 0.34, haze_factor);
		float lit_t = smoothstep(-0.14, edge_soft, ndl + (rvg - 0.5) * 0.12);
		float soft_wrap = clamp(ndl * 0.46 + 0.54, 0.0, 1.0);

		// 1) 山体自然受光与通透冷影（暗面受大气散射抬亮，远山对比度自动衰减，呈现真正空间感！）
		vec3 lit_land = ALBEDO * warm_lit_tint * 1.04;
		// 随距离抬升暗部基准明度：近山冷影清晰深翠，远山冷影自动转向清透天蓝淡紫！
		vec3 lifted_sh = mix(shadow_tint, sky_haze_col * 0.88, haze_factor * 0.62);
		vec3 cool_land = mix(ALBEDO * 0.64, lifted_sh, 0.48 + haze_factor * 0.22);
		cool_land *= mix(0.86, 1.06, soft_wrap);

		float eff_contrast = ridge_contrast * mix(1.0, 0.52, haze_factor);
		vec3 shaded_land = mix(cool_land, lit_land, mix(1.0 - eff_contrast, 1.0, lit_t));

		// 近中景山脊阳面轻提暖光笔触，远山自然淡出
		float crest_rim = smoothstep(0.62, 0.94, rvg) * lit_t * (1.0 - snow_w) * (1.0 - haze_factor * 0.85);
		shaded_land += warm_lit_tint * 0.065 * crest_rim;

		// 2) 雪脉自然明暗（阳面柔暖象牙白 vs 阴面淡天蓝，绝不生硬过曝）
		vec3 sn_lit = snow_lit_col * mix(vec3(0.98, 0.96, 0.92), vec3(1.03, 0.84, 0.70), twilight_warmth * 0.75);
		vec3 sn_sh  = mix(snow_shadow_col, sky_haze_col, haze_factor * 0.45);
		vec3 shaded_snow = mix(sn_sh, sn_lit, smoothstep(-0.10, 0.26, ndl));

		vec3 shaded = mix(shaded_land, shaded_snow, snow_w);

		// 3) 真实瑞利空气透视（物理散射核心：近山几乎零雾清晰饱满，远山与极远雪峰在明亮天际空气光中
		//    真正化开为空灵柔和的水彩蓝紫远影，暗部快速抬亮，彻底达成“近明远朦”！）
		vec3 target_haze = mix(sky_haze_col, vec3(0.94, 0.76, 0.78), twilight_warmth * 0.60);
		float lum_s = dot(shaded, vec3(0.299, 0.587, 0.114));
		float shadow_haze_boost = mix(1.16, 0.88, clamp(lum_s, 0.0, 1.0));
		float eff_haze = clamp(haze_factor * shadow_haze_boost * mix(1.0, 0.66, snow_w * 0.5), 0.0, 0.90);
		vec3 aerial = mix(shaded, target_haze, eff_haze);

		// 4) 山麓柔雾晕染（底部自然融入地平线与河谷雾气，近山轻、远山柔，托起层叠空间！）
		float mist_w = smoothstep(mist_top_y, mist_bot_y, v_wpos.y + (rvg - 0.5) * 3.5);
		mist_w = mist_w * mist_w * valley_mist_strength;
		vec3 target_mist = mix(valley_mist_col, vec3(0.96, 0.82, 0.72), twilight_warmth * 0.55);
		vec3 final_col = mix(aerial, target_mist, clamp(mist_w, 0.0, 0.86));

		// 远景水彩轻盈提亮（避免极远雪山发暗发灰，贴近参考图3的清透高调晴空远山感！）
		float far_air_lift = smoothstep(0.45, 0.86, haze_factor) * 0.10;
		vec3 norm_light = clamp(LIGHT_COLOR / max(max(LIGHT_COLOR.r, max(LIGHT_COLOR.g, LIGHT_COLOR.b)), 0.001), vec3(0.74), vec3(1.08));
		DIFFUSE_LIGHT += final_col * mix(vec3(1.0), norm_light, 0.30) * (1.08 + far_air_lift);
	}
}
