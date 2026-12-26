shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

// 《麦穗与爱情》V3 山坡融合型手绘水粉瀑布层岩着色器
// 彻底消除“暗棕泥块石柱生硬插在阳光绿草坡里”的突兀感：
// 1) 外缘缓坡、草肩与台顶（COLOR.g + 朝上法线）直接复用与路面地形完全一致的四季阳光草色与厚涂油画笔触 impasto_tex！
// 2) 露岩转为温暖通透的奶油砂岩/浅灰石色调，配合薰衣草钴蓝柔影（告别死沉暗褐色与脏棕描边）；
// 3) 仅在瀑布凹湾受水雾浸润区（COLOR.r）保留温润青苔湿岩，托起雪白灵动的双叠丝瀑！

uniform sampler2D detail_tex  : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D impasto_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex  : hint_normal,  filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 rock_sun_col     : source_color = vec3(0.76, 0.71, 0.61);
uniform vec3 rock_mid_col     : source_color = vec3(0.58, 0.54, 0.48);
uniform vec3 rock_crevice_col : source_color = vec3(0.35, 0.34, 0.39);
uniform vec3 rock_wet_col     : source_color = vec3(0.28, 0.36, 0.38);

// 直接与 RoadStreamer._set_terrain_palette() 四季草坡配色 1:1 实时同步！
uniform vec3 grass_sun_col    : source_color = vec3(0.58, 0.72, 0.36);
uniform vec3 grass_shade_col  : source_color = vec3(0.24, 0.48, 0.38);
uniform vec3 grass_crest_col  : source_color = vec3(0.84, 0.86, 0.46);

uniform vec3 shadow_tint      : source_color = vec3(0.46, 0.52, 0.84);
uniform vec3 warm_lit_tint    : source_color = vec3(1.12, 1.07, 0.94);
uniform float snow_amount     : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_wpos;
varying vec3 v_wnorm;
varying vec3 v_col; // r=wet_mask, g=grass_drape, b=ao_mask

vec3 _m289_3(vec3 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec2 _m289_2(vec2 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec3 _perm3(vec3 x)  { return _m289_3(((x * 34.0) + 1.0) * x); }

float snoise2(vec2 v) {
	const vec4 C = vec4(0.211324865405187, 0.366025403784439, -0.577350269189626, 0.024390243902439);
	vec2 i = floor(v + dot(v, C.yy));
	vec2 x0 = v - i + dot(i, C.xx);
	vec2 i1 = (x0.x > x0.y) ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
	vec4 x12 = x0.xyxy + C.xxzz;
	x12.xy -= i1;
	i = _m289_2(i);
	vec3 p = _perm3(_perm3(i.y + vec3(0.0, i1.y, 1.0)) + i.x + vec3(0.0, i1.x, 1.0));
	vec3 m = max(0.5 - vec3(dot(x0, x0), dot(x12.xy, x12.xy), dot(x12.zw, x12.zw)), 0.0);
	m = m * m;
	m = m * m;
	vec3 x = 2.0 * fract(p * C.www) - 1.0;
	vec3 h = abs(x) - 0.5;
	vec3 ox = floor(x + 0.5);
	vec3 a0 = x - ox;
	m *= 1.79284291400159 - 0.85373472095314 * (a0 * a0 + h * h);
	vec3 g;
	g.x = a0.x * x0.x + h.x * x0.y;
	g.yz = a0.yz * x12.xz + h.yz * x12.yw;
	return clamp(0.5 + 65.0 * dot(m, g), 0.0, 1.0);
}

vec3 sample_triplanar(sampler2D tex, vec3 p, vec3 n, float sc) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	return texture(tex, p.zy * sc).rgb * w.x
		+ texture(tex, p.xz * sc).rgb * w.y
		+ texture(tex, p.xy * sc).rgb * w.z;
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_col = COLOR.rgb;
}

void fragment() {
	vec3 n = normalize(v_wnorm);
	float wet_mask    = clamp(v_col.r, 0.0, 1.0);
	float grass_drape = clamp(v_col.g, 0.0, 1.0);
	float ao_mask     = clamp(v_col.b, 0.52, 1.0);

	// 1. 手绘块面沉积岩肌理（减弱机械平滑波浪斑马纹，强化水粉笔触块面与自然折裂岩缝！）
	float macro_n = snoise2(v_wpos.xz * 0.24 + vec2(3.1, 7.4));
	float side_n  = snoise2(vec2(v_wpos.x * 0.36 + v_wpos.z * 0.32, v_wpos.y * 0.38));
	float block_n = snoise2(vec2(v_wpos.x * 0.78 - v_wpos.z * 0.64, v_wpos.y * 0.52 + macro_n * 1.4));
	float strata_coord = v_wpos.y * 0.92 + v_wpos.x * 0.14 - v_wpos.z * 0.11 + (macro_n - 0.5) * 2.4 + (side_n - 0.5) * 1.1;
	float strata_band  = sin(strata_coord * 3.14159) * 0.5 + 0.5;
	float strata_step  = smoothstep(0.24, 0.78, strata_band * 0.52 + block_n * 0.48);

	float crack_n = snoise2(vec2(v_wpos.x * 0.72 + v_wpos.z * 0.58 + (macro_n - 0.5) * 0.9, v_wpos.y * 0.34 + side_n * 0.95));
	float crevice = smoothstep(0.20, 0.54, crack_n);

	// 2. 双层厚涂油画与水粉肌理（与地面 stylized_summer_terrain 笔触统一）
	vec3 det = sample_triplanar(detail_tex, v_wpos, n, 0.38);
	vec3 imp = sample_triplanar(impasto_tex, v_wpos, n, 0.52);
	float brush_v = dot(det, vec3(0.333)) * 0.45 + dot(imp, vec3(0.333)) * 0.55;
	float imp_facet = smoothstep(0.24, 0.76, imp.r * 0.58 + block_n * 0.42);

	// 3. 温暖阳光砂岩/灰岩基底（明朗手绘块面，告别平滑斑马纹与浑浊黑褐！）
	vec3 rock_c = mix(rock_mid_col, rock_sun_col, strata_step * 0.46 + imp_facet * 0.42);
	rock_c = mix(rock_crevice_col, rock_c, 0.64 + 0.36 * crevice);
	rock_c *= mix(0.86, 1.14, brush_v);
	// 岩面零星嵌入柔和苔斑，避免大块裸岩显光秃
	float moss_fleck = smoothstep(0.56, 0.84, snoise2(v_wpos.xy * 0.85 + vec2(v_wpos.z * 0.6, 2.3)) * 0.62 + imp.g * 0.38) * (1.0 - snow_amount * 0.85);
	rock_c = mix(rock_c, mix(grass_shade_col, grass_sun_col, 0.45), moss_fleck * 0.34);
	// 仅瀑布喷雾凹槽区湿润深青石（自然衬出白色丝瀑）
	rock_c = mix(rock_c, rock_wet_col * (0.90 + 0.24 * brush_v), wet_mask * 0.52);

	// 4. 与周围山坡无缝统一的四季厚涂草被（朝上坡顶与外缘肩坡平滑覆草，正面陡峭层岩清晰露出暖砂岩与苔石！）
	float grass_n = snoise2(v_wpos.xz * 0.44 + vec2(macro_n * 1.9, v_wpos.y * 0.38));
	float up_factor = smoothstep(0.46, 0.80, n.y + (grass_n - 0.48) * 0.30);
	float g_blend = clamp(max(up_factor * 0.96, smoothstep(0.32, 0.82, grass_drape + (grass_n - 0.5) * 0.28)) * (1.0 - wet_mask * 0.78), 0.0, 1.0);

	float imp_step = smoothstep(0.24, 0.78, imp.r * 0.62 + grass_n * 0.38);
	vec3 grass_c = mix(grass_shade_col, grass_sun_col, imp_step);
	grass_c = mix(grass_c, grass_crest_col, smoothstep(0.52, 0.88, imp.g * 0.55 + n.y * 0.45 + (macro_n - 0.5) * 0.28) * 0.72);
	grass_c *= mix(0.92, 1.08, brush_v);

	vec3 base_c = mix(rock_c, grass_c, g_blend);

	// 5. 冬季覆雪同步（崖顶、缓台与草坡自然积雪）
	float snow_m = clamp(smoothstep(0.30, 0.72, n.y + (grass_n - 0.5) * 0.24 + grass_drape * 0.35) * snow_amount, 0.0, 1.0);
	vec3 snow_c = mix(vec3(0.86, 0.90, 0.97), vec3(0.98, 0.98, 0.97), brush_v);
	base_c = mix(base_c, snow_c, snow_m);

	vec3 n_tex = sample_triplanar(normal_tex, v_wpos, n, 0.40);
	NORMAL_MAP = n_tex;
	NORMAL_MAP_DEPTH = mix(0.22, 0.12, g_blend);

	ALBEDO = clamp(base_c * ao_mask, vec3(0.0), vec3(1.0));
	ROUGHNESS = mix(0.92, 0.56, wet_mask * (1.0 - g_blend * 0.80));
	METALLIC = 0.0;
	SPECULAR = mix(0.08, 0.24, wet_mask * (1.0 - g_blend));
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float ndl = dot(NORMAL, LIGHT);
		float wrap = clamp(ndl * 0.52 + 0.48, 0.0, 1.0);
		float lit_t = smoothstep(-0.08, 0.32, ndl) * ATTENUATION;
		vec3 cool_sh = mix(ALBEDO * 0.64, ALBEDO * shadow_tint * 1.18, 0.52);
		vec3 lit_c = ALBEDO * warm_lit_tint * 0.96;
		vec3 col = mix(cool_sh * mix(0.86, 1.06, wrap), lit_c, lit_t);
		DIFFUSE_LIGHT += col * LIGHT_COLOR * 0.78;
	}
}
