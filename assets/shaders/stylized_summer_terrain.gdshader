shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

// 《麦穗与爱情》V5 真实手绘油画厚涂笔触 + 六大生态差异化土地 Shader
// 彻底消灭方格噪声/低劣像素块与三角硬折面：
// 1) 全程禁用方格双线性 vnoise2 笔触，改用 1024×1024 真实烘焙弧形猪鬃厚涂笔触贴图 (impasto_brush_tex)
//    + 干画法水粉土岩贴图 (earth_brush_tex) + 真实颜料脊法线 (impasto_normal_tex)，双旋转非周期采样零重复感；
// 2) 宏观地貌过渡仅使用无方格轴向的 2D Simplex 梯度噪声 (snoise2)，线条柔顺如水彩晕染；
// 3) 完整保留六大生态截然不同的自然道路与大地色彩分色（参考印象派厚涂与地中海手绘效果图）：
//    0 清溪麦谷 · 1 飞瀑红峡 · 2 幽深秘林 · 3 无垠草原 · 4 起伏丘陵 · 5 无边金麦田

uniform sampler2D gouache_broad_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gouache_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D impasto_brush_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D impasto_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_brush_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 road_center_col : source_color = vec3(0.87, 0.78, 0.63);
uniform vec3 road_rut_col : source_color = vec3(0.64, 0.52, 0.39);
uniform vec3 road_edge_col : source_color = vec3(0.60, 0.56, 0.40);
uniform vec3 grass_sun_col : source_color = vec3(0.56, 0.72, 0.34);
uniform vec3 grass_shade_col : source_color = vec3(0.24, 0.48, 0.36);
uniform vec3 grass_crest_col : source_color = vec3(0.84, 0.85, 0.42);
uniform vec3 pebble_col : source_color = vec3(0.68, 0.64, 0.59);
uniform vec3 bank_earth_col : source_color = vec3(0.50, 0.44, 0.37);
uniform vec3 bank_moss_col : source_color = vec3(0.28, 0.52, 0.38);

uniform vec3 shadow_tint : source_color = vec3(0.46, 0.52, 0.82);
uniform vec3 warm_lit_tint : source_color = vec3(1.12, 1.07, 0.94);
uniform float brush_strength : hint_range(0.0, 0.6) = 0.36;
uniform float cloud_shadow_strength : hint_range(0.0, 0.55) = 0.22;
uniform vec2 cloud_shadow_vel = vec2(0.0085, 0.0042);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_color;
varying float v_brush_broad;
varying float v_cloud_shadow;
varying float v_wind_sheen;
varying float v_road_mask;

vec2 hash22(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// 真正的 2D Simplex 三角晶格梯度噪声（无横竖方格轴向、零像素马赛克感！返回 [0, 1]）
vec3 _mod289_3(vec3 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec2 _mod289_2(vec2 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec3 _permute3(vec3 x) { return _mod289_3(((x * 34.0) + 1.0) * x); }

float snoise2(vec2 v) {
	const vec4 C = vec4(0.211324865405187, 0.366025403784439, -0.577350269189626, 0.024390243902439);
	vec2 i = floor(v + dot(v, C.yy));
	vec2 x0 = v - i + dot(i, C.xx);
	vec2 i1 = (x0.x > x0.y) ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
	vec4 x12 = x0.xyxy + C.xxzz;
	x12.xy -= i1;
	i = _mod289_2(i);
	vec3 p = _permute3(_permute3(i.y + vec3(0.0, i1.y, 1.0)) + i.x + vec3(0.0, i1.x, 1.0));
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

// 真正的 Voronoi 多边形古道石板（返回: x=到石缝距离(0缝->1石心), y=石块随机色相ID, z=石块随机明暗）
vec3 voronoi_flagstone(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float md1 = 8.0;
	float md2 = 8.0;
	vec2 best_o = vec2(0.5);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(n + g);
			vec2 r = g + o * 0.82 - f;
			float d = length(r);
			if (d < md1) {
				md2 = md1;
				md1 = d;
				best_o = o;
			} else if (d < md2) {
				md2 = d;
			}
		}
	}
	return vec3(md2 - md1, best_o.x, best_o.y);
}

// 与 RoadStreamer.get_biome_weights(z) 完全同步的逐像素 6 生态连续权重
void eval_biome_weights(float z_pos, out float w0, out float w1, out float w2, out float w3, out float w4, out float w5) {
	if (z_pos >= -14.0) {
		w0 = 1.0; w1 = 0.0; w2 = 0.0; w3 = 0.0; w4 = 0.0; w5 = 0.0;
		return;
	}
	float dist = -z_pos + 12.0;
	float u = mod(dist, 252.0) / 42.0;
	float bw = 0.24;
	float d0 = min(abs(u - 0.5), 6.0 - abs(u - 0.5));
	float d1 = min(abs(u - 1.5), 6.0 - abs(u - 1.5));
	float d2 = min(abs(u - 2.5), 6.0 - abs(u - 2.5));
	float d3 = min(abs(u - 3.5), 6.0 - abs(u - 3.5));
	float d4 = min(abs(u - 4.5), 6.0 - abs(u - 4.5));
	float d5 = min(abs(u - 5.5), 6.0 - abs(u - 5.5));
	w0 = 1.0 - smoothstep(0.5 - bw, 0.5 + bw, d0);
	w1 = 1.0 - smoothstep(0.5 - bw, 0.5 + bw, d1);
	w2 = 1.0 - smoothstep(0.5 - bw, 0.5 + bw, d2);
	w3 = 1.0 - smoothstep(0.5 - bw, 0.5 + bw, d3);
	w4 = 1.0 - smoothstep(0.5 - bw, 0.5 + bw, d4);
	w5 = 1.0 - smoothstep(0.5 - bw, 0.5 + bw, d5);
	float s = max(w0 + w1 + w2 + w3 + w4 + w5, 0.0001);
	w0 /= s; w1 /= s; w2 /= s; w3 /= s; w4 /= s; w5 /= s;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	// 两组非整数比例旋转坐标，彻底打破大草坡上的任何贴图重复感！
	vec2 wp_rot1 = vec2(wp.x * 0.809 - wp.y * 0.588, wp.x * 0.588 + wp.y * 0.809);
	vec2 wp_rot2 = vec2(wp.x * -0.454 + wp.y * 0.891, -wp.x * 0.891 - wp.y * 0.454);

	float w_creek, w_gorge, w_forest, w_prairie, w_hills, w_wheat;
	eval_biome_weights(v_world_pos.z, w_creek, w_gorge, w_forest, w_prairie, w_hills, w_wheat);

	float snow_like = smoothstep(0.76, 0.90, dot(grass_sun_col, vec3(0.333)));

	// =========================================================================
	// 零方格有机宏观场（2D Simplex） + 真实 1024 手绘油画笔触贴图多尺度采样
	// =========================================================================
	float patch_xl = snoise2(wp * 0.048 + vec2(3.7, 9.1));
	float patch_md = snoise2(wp * 0.17 + vec2(11.2, 4.5));
	float patch_sm = snoise2(wp * 0.52 + vec2(2.3, 7.8));
	float color_zone = patch_xl * 0.58 + patch_md * 0.42;

	// 真实弧形猪鬃油画厚涂笔触（近景清晰可见每一道弯曲画笔的笔锋与颜料冷暖分色！）
	vec2 uv_imp_broad = wp * 0.095;
	vec2 uv_imp_fine  = wp_rot1 * 0.215 + vec2(0.37, 0.61);
	vec4 imp_broad = texture(impasto_brush_tex, uv_imp_broad);
	vec4 imp_fine  = texture(impasto_brush_tex, uv_imp_fine);
	// 强化单笔对比曲线，保留饱满油画颜料质感（绝不平淡发糊）
	float imp_mix = smoothstep(0.30, 0.70, patch_md);
	float stroke_val  = smoothstep(0.14, 0.86, mix(imp_broad.r, imp_fine.r, 0.48 + 0.24 * imp_mix));
	float stroke_temp = smoothstep(0.14, 0.86, mix(imp_broad.g, imp_fine.g, 0.54 + 0.20 * (1.0 - imp_mix)));
	float stroke_h    = mix(imp_broad.b, imp_fine.b, 0.56);
	float bristle_t   = imp_fine.a;

	// 真实干画法土岩/碎石/落叶/麦秸手绘笔触贴图（完全无圆点、无方格！）
	vec4 earth_broad = texture(earth_brush_tex, wp * 0.14);
	vec4 earth_fine  = texture(earth_brush_tex, wp_rot2 * 0.38 + vec2(0.29, 0.73));
	float earth_stroke = earth_broad.r * 0.54 + earth_fine.r * 0.46;
	float earth_fleck  = earth_fine.g;
	float earth_fleck2 = earth_broad.g;
	float earth_wash   = earth_broad.b * 0.62 + patch_md * 0.38;
	float paper_tooth  = earth_fine.a;

	// 柔和云影慢移与风吹草浪光泽
	float t_step = floor(TIME * 8.0) / 8.0;
	vec2 cloud_uv = wp * 0.011 - t_step * cloud_shadow_vel;
	float c_n1 = snoise2(cloud_uv * 2.4);
	float c_n2 = snoise2(cloud_uv * 4.8 + vec2(5.1, 2.7));
	v_cloud_shadow = smoothstep(0.48, 0.78, c_n1 * 0.65 + c_n2 * 0.35) * cloud_shadow_strength;

	float wind_phase = dot(wp, vec2(0.11, 0.08)) - TIME * 1.15;
	float wind_gust = sin(wind_phase + patch_xl * 3.6) * 0.5 + 0.5;
	v_wind_sheen = smoothstep(0.46, 0.90, wind_gust) * 0.16;
	v_brush_broad = stroke_val * 0.62 + color_zone * 0.38;

	// =========================================================================
	// 一、随 6 大生态动态变化的自然路宽与柔顺手绘边缘
	// =========================================================================
	float abs_lat = v_color.r * 3.2;
	float base_half_w = w_creek * 1.38 + w_gorge * 1.56 + w_forest * 1.14 + w_prairie * 0.88 + w_hills * 1.48 + w_wheat * 1.62;
	float width_breathe = (patch_xl - 0.5) * 0.46 + (patch_md - 0.5) * 0.28;
	float edge_jitter = (stroke_val - 0.5) * 0.42 + (patch_sm - 0.5) * 0.44 + width_breathe;
	float road_half_w = max(0.68, base_half_w + edge_jitter);
	float road_blend = smoothstep(road_half_w - 0.16, road_half_w + 0.24, abs_lat);
	v_road_mask = 1.0 - road_blend;

	// =========================================================================
	// 二、六大生态差异化手绘路面（由真实干画法笔触 + 嵌地石板驱动，零像素网格！）
	// =========================================================================
	// 0) 清溪麦谷 · 乡村沙土碎石路
	vec3 creek_dry = road_center_col * vec3(0.84, 0.81, 0.76);
	vec3 creek_damp = road_rut_col * vec3(0.85, 0.82, 0.78);
	vec3 r_creek = mix(creek_damp, creek_dry, smoothstep(0.24, 0.76, earth_wash * 0.60 + earth_stroke * 0.40));
	float path_drift = (patch_xl - 0.5) * 0.55 + (patch_md - 0.5) * 0.26;
	float wear_strip = exp(-pow((abs_lat - abs(path_drift) * 0.72) / 0.44, 2.0)) * smoothstep(0.32, 0.76, patch_xl);
	r_creek = mix(r_creek, bank_earth_col * 0.96, wear_strip * 0.30);
	// 河滩不规则手绘碎石短笔触
	float gravel_zone = smoothstep(0.38, 0.74, patch_md * 0.58 + earth_wash * 0.42);
	float gravel_hi = smoothstep(0.60, 0.82, earth_fleck) * gravel_zone;
	float gravel_lo = smoothstep(0.38, 0.16, earth_fleck) * gravel_zone;
	r_creek = mix(r_creek, pebble_col * 1.04, gravel_hi * 0.62);
	r_creek = mix(r_creek, road_rut_col * 0.72, gravel_lo * 0.36);
	float c_grass_0 = exp(-pow((abs_lat - path_drift * 0.32) / 0.32, 2.0)) * smoothstep(0.46, 0.76, patch_md * 0.52 + stroke_val * 0.48);
	r_creek = mix(r_creek, mix(grass_shade_col, grass_sun_col, stroke_temp), c_grass_0 * 0.76 * (1.0 - snow_like));

	// 1) 飞瀑红峡 · 风化红砂岩岩板山径
	vec3 fg_gorge = voronoi_flagstone(wp * vec2(0.72, 0.58) + vec2(earth_stroke * 0.16, patch_md * 0.20));
	float gorge_slab = smoothstep(0.05, 0.15, fg_gorge.x);
	vec3 g_stone_a = vec3(0.80, 0.57, 0.42);
	vec3 g_stone_b = vec3(0.64, 0.44, 0.34);
	vec3 g_stone_c = vec3(0.86, 0.71, 0.54);
	vec3 gorge_rock = mix(mix(g_stone_a, g_stone_b, fg_gorge.y), g_stone_c, smoothstep(0.55, 0.90, fg_gorge.z));
	vec3 gorge_dust = vec3(0.55, 0.38, 0.28) * mix(0.88, 1.12, earth_stroke);
	vec3 r_gorge = mix(gorge_dust, gorge_rock * mix(0.88, 1.14, earth_stroke), gorge_slab * 0.80);
	r_gorge = mix(r_gorge, bank_moss_col * 0.95, smoothstep(0.08, 0.01, fg_gorge.x) * smoothstep(0.45, 0.80, patch_xl) * 0.58 * (1.0 - snow_like));

	// 2) 幽深秘林 · 湿润林土落叶苔径（真实干画法落叶笔锋，绝无圆点与方块！）
	vec3 r_forest = mix(vec3(0.34, 0.25, 0.18), vec3(0.49, 0.37, 0.26), smoothstep(0.24, 0.78, earth_wash * 0.55 + earth_stroke * 0.45));
	float leaf_drift = smoothstep(0.28, 0.72, patch_xl * 0.46 + earth_wash * 0.30 + smoothstep(0.32, 1.15, abs_lat) * 0.32);
	float leaf_red  = smoothstep(0.60, 0.82, earth_fleck) * leaf_drift;
	float leaf_gold = smoothstep(0.62, 0.84, earth_fleck2) * leaf_drift;
	float leaf_rust = smoothstep(0.42, 0.70, earth_stroke) * leaf_drift;
	r_forest = mix(r_forest, vec3(0.52, 0.30, 0.16), leaf_rust * 0.48 * (1.0 - snow_like));
	r_forest = mix(r_forest, vec3(0.78, 0.36, 0.17), leaf_red * 0.78 * (1.0 - snow_like));
	r_forest = mix(r_forest, vec3(0.82, 0.57, 0.22), leaf_gold * 0.72 * (1.0 - snow_like));
	float forest_moss_edge = smoothstep(0.56, 1.16, abs_lat + (patch_sm - 0.5) * 0.46 + (stroke_val - 0.5) * 0.28);
	r_forest = mix(r_forest, mix(bank_moss_col * 0.86, grass_shade_col * 0.92, stroke_temp), forest_moss_edge * 0.78 * (1.0 - snow_like));

	// 3) 无垠草原 · 牧羊人双股油画草脊窄径
	vec3 r_prairie = mix(vec3(0.51, 0.42, 0.28), vec3(0.68, 0.57, 0.39), smoothstep(0.24, 0.78, earth_stroke * 0.58 + earth_wash * 0.42));
	float spine_shift = (patch_xl - 0.5) * 0.24;
	float prairie_center_spine = exp(-pow((abs_lat - abs(spine_shift) * 0.3) / 0.35, 2.0)) * smoothstep(0.24, 0.66, patch_md * 0.55 + stroke_val * 0.45 + 0.10);
	float prairie_cross_tuft = smoothstep(0.54, 0.80, stroke_val * 0.60 + patch_sm * 0.40) * smoothstep(0.22, 0.94, abs_lat);
	float prairie_edge_grass = smoothstep(0.54, 0.98, abs_lat + (stroke_val - 0.5) * 0.44);
	vec3 pr_grass_c = mix(grass_shade_col * 1.04, grass_sun_col * 0.98, smoothstep(0.22, 0.78, stroke_temp));
	pr_grass_c = mix(pr_grass_c, grass_crest_col * 0.96, smoothstep(0.64, 0.88, stroke_val) * 0.42);
	float pr_grass_mask = clamp(max(max(prairie_center_spine * 0.88, prairie_edge_grass * 0.84), prairie_cross_tuft * 0.74), 0.0, 0.92);
	r_prairie = mix(r_prairie, pr_grass_c, pr_grass_mask * (1.0 - snow_like));

	// 4) 起伏丘陵 · 古旧嵌地多色青石板盘山道
	vec3 fg_hill = voronoi_flagstone(wp * vec2(1.28, 1.05) + vec2(earth_broad.r * 0.22, earth_broad.b * 0.22));
	float stone_face = smoothstep(0.045, 0.135, fg_hill.x);
	float cobble_reveal = smoothstep(0.14, 0.56, patch_xl * 0.55 + patch_md * 0.45) * smoothstep(1.55, 0.75, abs_lat);
	vec3 c_slate = vec3(0.68, 0.69, 0.73);
	vec3 c_lime  = vec3(0.87, 0.82, 0.70);
	vec3 c_ochre = vec3(0.80, 0.68, 0.53);
	vec3 hill_stone_c = mix(mix(c_slate, c_lime, fg_hill.y), c_ochre, smoothstep(0.52, 0.88, fg_hill.z));
	hill_stone_c *= mix(0.88, 1.13, earth_stroke * 0.65 + paper_tooth * 0.35);
	vec3 seam_c = mix(road_rut_col * 0.76, bank_moss_col * 0.90, smoothstep(0.45, 0.80, patch_sm) * (1.0 - snow_like));
	vec3 cobble_surf = mix(seam_c, hill_stone_c, stone_face);
	vec3 r_hills = mix(mix(road_center_col * 0.84, road_edge_col * 0.90, 0.38), cobble_surf, cobble_reveal * 0.92);

	// 5) 无边金麦田 · 丰收金赭夯土农道与飘散金黄麦秸（饱和控曝，彻底告别惨白发灰）
	vec3 wheat_loam_hi = vec3(0.66, 0.49, 0.27);
	vec3 wheat_loam_lo = vec3(0.46, 0.33, 0.18);
	vec3 wheat_clay    = vec3(0.60, 0.39, 0.21);
	vec3 r_wheat = mix(wheat_loam_lo, wheat_loam_hi, smoothstep(0.20, 0.80, earth_wash * 0.48 + earth_stroke * 0.52));
	r_wheat = mix(r_wheat, wheat_clay, smoothstep(0.45, 0.80, patch_xl * 0.58 + patch_md * 0.42) * 0.55);
	float straw_zone = smoothstep(0.22, 0.70, patch_xl * 0.50 + earth_wash * 0.50 + 0.18);
	float straw_mask = max(smoothstep(0.60, 0.82, earth_fleck), smoothstep(0.64, 0.84, earth_fleck2)) * straw_zone;
	r_wheat = mix(r_wheat, vec3(0.90, 0.73, 0.24), straw_mask * 0.82 * (1.0 - snow_like));
	float wheat_verge = smoothstep(0.95, 1.55, abs_lat + (patch_sm - 0.5) * 0.44);
	r_wheat = mix(r_wheat, vec3(0.72, 0.58, 0.22), wheat_verge * 0.50 * (1.0 - snow_like));

	vec3 road_c = r_creek * w_creek + r_gorge * w_gorge + r_forest * w_forest + r_prairie * w_prairie + r_hills * w_hills + r_wheat * w_wheat;
	float winter_ice_mask = 0.0;

	// =========================================================================
	// 二·续、真正层次丰富的手绘冬日雪径（彻底告别惨白光秃粉纸带！）
	// 保留六生态各自冻土/石板/红岩底质 + 路肩风吹积雪舌 + 踩实蓝灰雪辙/泥雪杂砾 + 石缝厚雪 + 冰斑反光
	// =========================================================================
	if (snow_like > 0.01) {
		// 1) 低温湿暗的冻土/冻岩/枯草底层（拉出厚重明暗对比，不再与白雪糊成惨白一片！）
		vec3 frozen_earth = mix(road_c * vec3(0.62, 0.59, 0.61), vec3(0.30, 0.27, 0.28), 0.30);
		// 融雪泥泞深色斑与冻砾/枯枝碎屑
		float slush_mud = smoothstep(0.32, 0.74, earth_wash * 0.55 + patch_md * 0.45) * smoothstep(1.25, 0.15, abs_lat);
		frozen_earth = mix(frozen_earth, vec3(0.26, 0.22, 0.20), slush_mud * 0.46);
		frozen_earth = mix(frozen_earth, vec3(0.42, 0.36, 0.31), smoothstep(0.58, 0.84, earth_fleck) * 0.52);
		// 秘林/麦田冬季残落针叶与枯麦秸点缀雪泥
		float twig_fleck = smoothstep(0.66, 0.88, earth_fleck2) * (w_forest * 0.85 + w_wheat * 0.75 + w_creek * 0.45);
		frozen_earth = mix(frozen_earth, vec3(0.46, 0.31, 0.18), twig_fleck * 0.65);

		// 2) 不均匀风吹积雪舌与踩踏坑洼雪壳（绝非均匀粉白平涂！）
		float walk_drift = (patch_xl - 0.5) * 0.48 + (patch_md - 0.5) * 0.24;
		float track_dist = abs(abs_lat - abs(walk_drift) * 0.45);
		// 路肩向路心不规则蔓延的厚积雪舌
		float verge_snow = smoothstep(0.38, 1.32, abs_lat + (patch_xl - 0.5) * 0.92 + (stroke_val - 0.5) * 0.48);
		// 路心断续残雪枕（行人踩压过的凹凸脚印/雪块纹理）
		float center_snow_drift = smoothstep(0.38, 0.76, patch_xl * 0.52 + earth_wash * 0.30 + stroke_val * 0.18) * smoothstep(0.28, 0.78, earth_stroke + 0.12);
		// 草原窄径与秘林覆雪更深，踩出中间一道曲折深泥雪脚印小径
		float deep_cover_bias = w_prairie * 0.34 + w_forest * 0.16;
		float raw_snow = clamp(max(verge_snow, center_snow_drift * (0.68 + deep_cover_bias)), 0.0, 1.0);
		// 行人踩踏主径把积雪踩薄露出泥雪与踩实灰蓝雪壳
		float trample_cut = exp(-pow(track_dist / 0.42, 2.0)) * smoothstep(0.24, 0.78, earth_fleck * 0.55 + patch_sm * 0.45);
		float road_snow_amt = clamp(raw_snow - trample_cut * 0.62, 0.0, 1.0);

		// 3) 丘陵青石板 & 红峡岩板：积雪厚厚嵌进石缝，露出深色风化冻石顶面（极富电影质感！）
		float cobble_seam_snow = (1.0 - stone_face) * cobble_reveal * w_hills * 0.94;
		float cobble_top_clear = stone_face * cobble_reveal * w_hills * 0.72;
		float gorge_seam_snow  = (1.0 - gorge_slab) * w_gorge * 0.88;
		float gorge_top_clear  = gorge_slab * w_gorge * 0.65;
		road_snow_amt = clamp(max(road_snow_amt, max(cobble_seam_snow, gorge_seam_snow)) - max(cobble_top_clear, gorge_top_clear) * (1.0 - verge_snow * 0.65), 0.0, 1.0);

		// 4) 阳光纸白积雪 vs 踩实冷钴蓝阴影雪壳（明暗丰富、笔触鲜明）
		vec3 snow_bright = vec3(0.95, 0.97, 1.00);
		vec3 snow_pack_blue = vec3(0.64, 0.74, 0.90);
		vec3 road_snow_col = mix(snow_pack_blue, snow_bright, smoothstep(0.22, 0.78, stroke_val * 0.60 + earth_stroke * 0.40));
		// 踩踏泥雪边缘带一层融雪灰蓝冰霜晕染
		float snow_edge_rim = smoothstep(0.15, 0.50, road_snow_amt) * smoothstep(0.82, 0.45, road_snow_amt);
		vec3 winter_road = mix(frozen_earth, road_snow_col, smoothstep(0.24, 0.74, road_snow_amt));
		winter_road = mix(winter_road, vec3(0.52, 0.58, 0.72), snow_edge_rim * 0.36);

		// 5) 晶莹薄冰洼斑（冬日融雪重冻的光滑冰面，反射蓝天与冷阳高光！）
		winter_ice_mask = smoothstep(0.60, 0.82, patch_md * 0.56 + earth_wash * 0.44) * (1.0 - smoothstep(0.45, 0.78, road_snow_amt)) * smoothstep(1.10, 0.25, abs_lat) * snow_like;
		vec3 ice_puddle_col = mix(vec3(0.44, 0.58, 0.76), vec3(0.74, 0.85, 0.96), smoothstep(0.30, 0.80, stroke_val));
		winter_road = mix(winter_road, ice_puddle_col, winter_ice_mask * 0.78);

		road_c = mix(road_c, winter_road, snow_like);
	}
	road_c *= mix(0.89, 1.11, earth_stroke * 0.62 + paper_tooth * 0.38);

	// =========================================================================
	// 三、真正参考印象派厚涂效果图的油画草坡/林地/红岩/金麦大地（逐笔锋饱满冷暖分色，杜绝高坡漂白！）
	// =========================================================================
	float slope = clamp(1.0 - v_world_normal.y, 0.0, 1.0);

	// 每道弯曲油画笔触独立携带冷暖色温 (stroke_temp) 与明暗 (stroke_val)，形成浓郁莫奈/梵高草坡！
	float zone_t = clamp(color_zone * 0.46 + stroke_temp * 0.54, 0.0, 1.0);
	vec3 teal_shadow_green  = mix(grass_shade_col, vec3(0.10, 0.44, 0.42), 0.42 * (1.0 - snow_like));
	vec3 vivid_meadow_green = mix(grass_sun_col * vec3(0.92, 0.98, 0.86), vec3(0.32, 0.66, 0.28), 0.30 * (1.0 - snow_like));
	vec3 sunlit_gold_green  = mix(grass_crest_col * vec3(0.92, 0.90, 0.74), vec3(0.84, 0.78, 0.24), 0.42 * (1.0 - snow_like));

	// 三段式浓郁印象派冷暖分色油画色带（绝不因海拔漂白！）
	vec3 meadow_c = mix(teal_shadow_green, vivid_meadow_green, smoothstep(0.16, 0.52, zone_t));
	meadow_c = mix(meadow_c, sunlit_gold_green, smoothstep(0.54, 0.88, zone_t) * 0.74);

	// 单个独立猪鬃笔锋的鲜明冷暖跳色（参考图1/图2的饱满厚涂笔触层次！）
	float bright_dab = smoothstep(0.62, 0.88, stroke_val) * (1.0 - slope * 0.45);
	float cool_dab   = smoothstep(0.38, 0.12, stroke_temp);
	meadow_c = mix(meadow_c, sunlit_gold_green * 1.06, bright_dab * 0.46 * (1.0 - snow_like));
	meadow_c = mix(meadow_c, teal_shadow_green * 0.88, cool_dab * 0.42 * (1.0 - snow_like));

	// 按 6 大生态差异化大地草坡基调（均保留丰富饱和笔触，绝不漂成浅奶油白！）
	vec3 forest_ground = mix(teal_shadow_green * vec3(0.82, 0.88, 0.82), vec3(0.48, 0.33, 0.19), smoothstep(0.40, 0.80, earth_wash) * 0.50);
	vec3 prairie_ground = mix(
		mix(teal_shadow_green * 1.05, vivid_meadow_green * 1.04, smoothstep(0.22, 0.76, stroke_temp)),
		sunlit_gold_green * 1.00,
		smoothstep(0.48, 0.88, patch_xl * 0.52 + stroke_val * 0.48) * 0.62
	);
	vec3 wheat_ground = mix(
		mix(vec3(0.36, 0.30, 0.13), vec3(0.58, 0.44, 0.17), stroke_temp),
		vec3(0.75, 0.58, 0.21),
		smoothstep(0.46, 0.86, stroke_val) * 0.65
	);
	meadow_c = mix(meadow_c, forest_ground, w_forest * 0.70 * (1.0 - snow_like));
	meadow_c = mix(meadow_c, prairie_ground, w_prairie * 0.68 * (1.0 - snow_like));
	meadow_c = mix(meadow_c, wheat_ground, w_wheat * 0.84 * (1.0 - snow_like));

	// 改用有机宏观光斑与风浪提亮（严禁用绝对海拔 v_world_pos.y 导致高山草原/高坡漂白！）
	float sun_patch = smoothstep(0.54, 0.86, patch_xl * 0.62 + stroke_val * 0.38) * (1.0 - slope * 0.5);
	meadow_c = mix(meadow_c, sunlit_gold_green * 1.05, sun_patch * 0.26 * (1.0 - snow_like));
	meadow_c = mix(meadow_c, sunlit_gold_green * 1.08, v_wind_sheen * (1.0 - slope) * 0.80);

	// 猪鬃笔触明暗节奏（赋予厚涂油画立体感与生动笔锋）
	meadow_c *= mix(0.82, 1.15, stroke_val * 0.70 + bristle_t * 0.30);

	// 冬季雪坡专属印象派风纹与冷蓝雪影（拒绝平白塑料雪坡，呈现生动厚涂笔触与风蚀枯草冻土斑！）
	if (snow_like > 0.01) {
		float drift_wave = sin(wp.x * 0.52 + wp.y * 0.36 + patch_xl * 4.2 + stroke_val * 1.4) * 0.5 + 0.5;
		vec3 snow_crest  = vec3(0.96, 0.98, 1.00);
		vec3 snow_mid    = vec3(0.84, 0.89, 0.97);
		vec3 snow_trough = vec3(0.62, 0.71, 0.90);
		float s_t = clamp(drift_wave * 0.45 + stroke_val * 0.38 + color_zone * 0.17, 0.0, 1.0);
		vec3 snow_bank = mix(snow_trough, snow_mid, smoothstep(0.16, 0.52, s_t));
		snow_bank = mix(snow_bank, snow_crest, smoothstep(0.54, 0.86, s_t));
		// 风吹雪薄处隐约透出冷褐枯草冻土与枯叶笔触（打破大面积纯白单调！）
		float windswept_bare = smoothstep(0.68, 0.90, patch_md * 0.55 + earth_fleck * 0.45) * (1.0 - slope * 0.4);
		vec3 frost_turf = mix(vec3(0.46, 0.41, 0.35), vec3(0.64, 0.58, 0.48), stroke_temp);
		snow_bank = mix(snow_bank, frost_turf, windswept_bare * 0.48);
		meadow_c = mix(meadow_c, snow_bank, snow_like);
	}

	// 陡峭坡面与飞瀑红峡手绘层理砂岩崖壁（浓郁赭红陶土色阶 + 冬季陡崖依然露出风化暗岩与积雪夹层！）
	float canyon_w = clamp(max(v_color.a, w_gorge * 0.94), 0.0, 1.0);
	float strata = sin(v_world_pos.y * 3.8 + earth_stroke * 2.6 + patch_xl * 3.6) * 0.5 + 0.5;
	float strata_step = smoothstep(0.24, 0.52, strata) * 0.55 + smoothstep(0.62, 0.84, strata) * 0.45;
	vec3 sand_warm  = vec3(0.76, 0.46, 0.29);
	vec3 sand_terra = vec3(0.56, 0.30, 0.21);
	vec3 sand_ochre = vec3(0.80, 0.59, 0.35);
	vec3 canyon_cliff = mix(sand_terra, sand_warm, strata_step);
	canyon_cliff = mix(canyon_cliff, sand_ochre, smoothstep(0.46, 0.82, patch_md * 0.55 + earth_stroke * 0.45) * 0.60);
	canyon_cliff *= mix(0.82, 1.14, earth_stroke * 0.66 + stroke_val * 0.34);

	vec3 earth_strata = mix(bank_earth_col * 0.82, road_edge_col * 0.96, strata);
	vec3 rock_outcrop = mix(earth_strata, pebble_col * 0.88, smoothstep(0.48, 0.80, earth_wash));
	float steep_mask = smoothstep(0.22, 0.48, slope + (earth_stroke - 0.5) * 0.14);
	vec3 mixed_cliff = mix(rock_outcrop, canyon_cliff, clamp(canyon_w * 1.15 + smoothstep(0.32, 0.58, slope) * 0.45, 0.0, 1.0));
	float rock_blend = clamp(max(steep_mask * 0.76, canyon_w * (0.62 + slope * 0.48)), 0.0, 0.95);
	meadow_c = mix(meadow_c, mixed_cliff, rock_blend * (1.0 - snow_like * 0.34));

	// 印象派手绘野花点彩笔触（由短笔锋绘出，参考图1/图2的暖橙/金黄/奶油白油画花点，绝无规整圆点！）
	float fl_cluster = smoothstep(0.52, 0.80, patch_xl * 0.55 + patch_md * 0.45);
	float fl_dab = smoothstep(0.76, 0.90, earth_fleck) * fl_cluster * (1.0 - rock_blend * 0.88) * (1.0 - snow_like);
	vec3 fl_col = mix(vec3(0.98, 0.84, 0.34), vec3(0.98, 0.62, 0.46), smoothstep(0.35, 0.72, stroke_temp));
	fl_col = mix(fl_col, vec3(0.99, 0.96, 0.86), smoothstep(0.75, 0.92, earth_fleck2));
	meadow_c = mix(meadow_c, fl_col, fl_dab * 0.72);

	// 溪岸湿土青苔、湿润浸水暗沿与水彩砾石过渡（无河段自动清零）
	float bank_mask = smoothstep(0.10, 0.84, v_color.g + (earth_stroke - 0.5) * 0.44 + (patch_sm - 0.5) * 0.22) * smoothstep(0.01, 0.12, v_color.g);
	float wet_swash_zone = smoothstep(0.42, 0.88, v_color.g + (patch_sm - 0.5) * 0.24) * (1.0 - snow_like * 0.75);
	vec3 bank_c = mix(bank_moss_col, bank_earth_col, smoothstep(0.26, 0.74, earth_wash));
	bank_c = mix(bank_c, pebble_col * 0.96, smoothstep(0.58, 0.84, earth_fleck) * 0.56);
	// 近水拍岸湿润润泽暗化（模拟被溪浪打湿的深润鹅卵石与泥岸，与动态水缘自然融为一体！）
	bank_c *= mix(1.0, 0.74, wet_swash_zone);
	meadow_c = mix(meadow_c, bank_c, bank_mask * 0.88);

	// 路缘自然油画咬合过渡（冬季路肩加一道融雪冻泥碎砾暗沿，增强立体层次）
	float verge_band = exp(-pow((abs_lat - road_half_w) / 0.22, 2.0));
	vec3 final_albedo = mix(road_c, meadow_c, road_blend);
	vec3 verge_tint = mix(road_rut_col * 0.82, vec3(0.42, 0.46, 0.60), snow_like * 0.65);
	final_albedo = mix(final_albedo, verge_tint, verge_band * (0.20 + 0.18 * earth_stroke) * (1.0 - w_prairie * 0.55));
	final_albedo *= mix(0.90, 1.03, v_color.b);

	// 真实厚涂油画颜料脊法线贴图（冬季积雪增强路面凹凸与冰面反光对比！）
	vec3 n_imp_broad = texture(impasto_normal_tex, uv_imp_broad).rgb;
	vec3 n_imp_fine  = texture(impasto_normal_tex, uv_imp_fine).rgb;
	vec3 n_imp = normalize(mix(n_imp_broad, n_imp_fine, 0.56));
	vec3 n_earth = texture(gouache_normal_tex, wp_rot2 * 0.34).rgb;
	vec3 n_final = normalize(mix(n_earth, n_imp, max(road_blend, snow_like * 0.42)));

	float stone_relief = (w_hills * cobble_reveal * (1.0 - stone_face) + w_gorge * (1.0 - gorge_slab)) * v_road_mask;
	float base_rough = mix(0.88 - w_hills * cobble_reveal * 0.10, 0.88 - stroke_h * 0.10, road_blend) - bank_mask * 0.16;
	float base_spec  = mix(0.08 + w_hills * cobble_reveal * 0.08, 0.12, bank_mask);

	ALBEDO = final_albedo;
	NORMAL_MAP = n_final;
	NORMAL_MAP_DEPTH = mix(0.36 + stone_relief * 0.40 + snow_like * 0.16, 0.52, road_blend) * (1.0 - winter_ice_mask * 0.75);
	METALLIC = 0.0;
	ROUGHNESS = mix(base_rough, 0.18, winter_ice_mask);
	SPECULAR = mix(base_spec, 0.65, winter_ice_mask);
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		float ndl_local = max(dot(NORMAL, LIGHT), 0.0);
		float local_lit = smoothstep(0.0, 0.55, ndl_local) * ATTENUATION;
		DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * local_lit * 0.85;
	} else {
		float ndl = dot(NORMAL, LIGHT);
		float brush_mod = (v_brush_broad - 0.5) * 0.22;
		float lit_t = smoothstep(-0.22, 0.34, ndl + brush_mod) * mix(0.30, 1.0, ATTENUATION) * (1.0 - v_cloud_shadow);
		float wrap = clamp(ndl * 0.40 + 0.60, 0.0, 1.0);

		float al_luma = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
		vec3 hue_sh = mix(ALBEDO * shadow_tint * 1.18, shadow_tint * (0.40 + al_luma * 0.74), mix(0.36, 0.48, v_road_mask));
		vec3 sh_col = mix(hue_sh * 0.86, hue_sh * 1.12, wrap);

		// 路面适度控曝，保证手绘土色、青草小径、麦秸与古石板层次清晰不惨白
		vec3 lit_col = ALBEDO * warm_lit_tint * mix(1.0, 0.92, v_road_mask);

		DIFFUSE_LIGHT += mix(sh_col, lit_col, lit_t) * LIGHT_COLOR * 0.72;
	}
}
