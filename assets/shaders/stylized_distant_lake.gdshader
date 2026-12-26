shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx, fog_disabled;

// 《麦穗与爱情》V4 印象派远海/内陆大湖 Shader（呼应参考图2钴蓝海湾与暖金波光）
// 四周柔顺空气雾化羽化融入远山与谷底，零生硬矩形海平面边缘；冬季自动平顺结成冰蓝湖面！
uniform vec3 deep_cobalt_col : source_color = vec3(0.11, 0.34, 0.76);
uniform vec3 teal_mid_col    : source_color = vec3(0.20, 0.58, 0.84);
uniform vec3 sky_glint_col   : source_color = vec3(0.98, 0.94, 0.78);
uniform vec3 horizon_haze_col : source_color = vec3(0.78, 0.87, 0.96);
uniform vec3 sun_dir = vec3(0.45, 0.52, -0.72);
uniform float freeze_amount : hint_range(0.0, 1.0) = 0.0;
uniform float visibility_alpha : hint_range(0.0, 1.0) = 1.0;

varying vec2 v_uv;
varying vec3 v_wpos;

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

void vertex() {
	v_uv = UV;
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float t = TIME * 0.42 * (1.0 - freeze_amount * 0.92);

	// 横向印象派宽大水粉波浪带（呼应参考图2浓郁群青+天青横刷海面）
	float w1 = snoise2(vec2(v_wpos.x * 0.048 + t * 0.14, v_wpos.z * 0.15 - t * 0.09));
	float w2 = snoise2(vec2(v_wpos.x * 0.12 - t * 0.18,  v_wpos.z * 0.36 + t * 0.16));
	float wave_t = w1 * 0.56 + w2 * 0.44;
	float wave_step = smoothstep(0.26, 0.50, wave_t) * 0.54 + smoothstep(0.58, 0.82, wave_t) * 0.46;
	vec3 water_c = mix(deep_cobalt_col, teal_mid_col, wave_step);

	// 印象派横刷亮金阳光海面波光道
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_wpos);
	float spec_align = clamp(dot(normalize(vec3(-view_dir.x, 0.0, -view_dir.z)), normalize(vec3(sun_dir.x, 0.0, sun_dir.z))), 0.0, 1.0);
	float sun_path = pow(spec_align, 1.8) * 0.75 + 0.25;
	float shimmer = smoothstep(0.58, 0.84, w2 * 0.65 + w1 * 0.35) * sun_path * (1.0 - freeze_amount * 0.80);
	water_c = mix(water_c, sky_glint_col, shimmer * 0.78);

	// 冬季平顺结冰淡蓝雪湖（保留清冽冰裂蓝纹，不惨白）
	vec3 ice_c = mix(vec3(0.56, 0.72, 0.90), vec3(0.84, 0.91, 0.98), smoothstep(0.28, 0.76, w1));
	water_c = mix(water_c, ice_c, freeze_amount);

	// 远端地平线空气雾化融合
	float dist_fade = smoothstep(0.25, 0.95, 1.0 - v_uv.y);
	vec3 soft_haze = mix(horizon_haze_col * 0.88, vec3(0.56, 0.74, 0.94), 0.28);
	vec3 final_c = mix(water_c, soft_haze, dist_fade * 0.42 + 0.06);

	// 柔和椭圆岸界透明羽化（绝无生硬方框边界！）
	vec2 d_ov = (v_uv - vec2(0.5, 0.5)) * 2.0;
	float r_ov = length(d_ov) + (w1 - 0.5) * 0.16;
	float shore_alpha = 1.0 - smoothstep(0.64, 0.98, r_ov);

	ALBEDO = final_c * 0.78;
	EMISSION = final_c * 0.24 + sky_glint_col * shimmer * 0.36;
	ROUGHNESS = mix(0.26, 0.34, freeze_amount);
	METALLIC = 0.0;
	ALPHA = clamp(shore_alpha * visibility_alpha, 0.0, 0.96);
}
