shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx;

// 《麦穗之旅》V5 手绘水粉丝瀑 Shader
// 去除生硬白色圆斑高光与锐利贴片顶边，强化细腻纵向水彩拉丝、纸纹颗粒与柔和崖顶/潭底白沫过渡。
uniform vec3 water_deep_col : source_color = vec3(0.20, 0.46, 0.68);
uniform vec3 water_mid_col  : source_color = vec3(0.36, 0.67, 0.80);
uniform vec3 water_aqua_col : source_color = vec3(0.62, 0.84, 0.90);
uniform vec3 foam_col       : source_color = vec3(0.97, 0.95, 0.90);
uniform float flow_speed    : hint_range(0.2, 4.0) = 1.55;
uniform float freeze_amount : hint_range(0.0, 1.0) = 0.0;

varying float v_fall_t;
varying vec3 v_world_pos;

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
	v_fall_t = clamp(UV.y, 0.0, 1.0);
	float t = TIME * flow_speed * (1.0 - freeze_amount * 0.88);
	float billow = (sin(UV.y * 10.0 - t * 4.8 + UV.x * 7.0) * 0.045 + cos(UV.x * 12.0 - t * 2.6) * 0.020) * sin(UV.y * 3.14159);
	VERTEX.z += billow;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t_sm = TIME * flow_speed * (1.0 - freeze_amount * 0.90);
	float t_st = floor(TIME * 12.0) / 12.0 * flow_speed * (1.0 - freeze_amount * 0.90);
	float t = mix(t_sm, t_st, 0.36);

	// 垂直拉丝湍流（主水股 + 细丝水彩白线 + 轻微彩铅颗粒）
	float warp = (snoise2(vec2(UV.x * 4.2, UV.y * 2.2 - t * 0.90)) - 0.5) * 0.34;
	float s_broad = snoise2(vec2((UV.x + warp * 0.24) * 6.8,  UV.y * 1.6 - t * 1.18));
	float s_silk  = snoise2(vec2((UV.x - warp * 0.18) * 15.0, UV.y * 2.8 - t * 1.82));
	float s_fine  = snoise2(vec2((UV.x + warp * 0.10) * 30.0, UV.y * 4.2 - t * 2.55));
	float paper_grain = snoise2(v_world_pos.xy * 11.5);

	float stream_val = s_broad * 0.50 + s_silk * 0.34 + s_fine * 0.16;
	vec3 col = mix(water_deep_col, water_mid_col, smoothstep(0.24, 0.64, stream_val));
	col = mix(col, water_aqua_col, smoothstep(0.52, 0.82, s_silk * 0.62 + s_broad * 0.38) * 0.62);

	// 细腻纵向手绘白水丝（去掉强塑料感圆形高光！）
	float silk_ribbon = smoothstep(0.66, 0.86, s_silk * 0.64 + s_fine * 0.36);
	float fine_thread = smoothstep(0.72, 0.90, s_fine) * smoothstep(0.32, 0.72, s_broad);

	// 崖顶柔和浪脊 + 潭底撞石滚沸白沫
	float top_lip = smoothstep(0.22, 0.04, v_fall_t + (s_broad - 0.5) * 0.10);
	float bot_boil = smoothstep(0.70, 0.96, v_fall_t + (s_silk - 0.5) * 0.16);
	float side_dist = abs(UV.x - 0.5) * 2.0;
	float edge_lace = smoothstep(0.64, 0.96, side_dist + (s_silk - 0.5) * 0.24) * 0.48;

	float foam = clamp(max(max(top_lip * 0.76, bot_boil * 0.92), silk_ribbon * 0.66 + fine_thread * 0.40 + edge_lace), 0.0, 1.0);
	col = mix(col, foam_col, foam);
	// 水彩纸纹轻微渗透
	col *= mix(0.95, 1.05, paper_grain);

	// 柔和丝状日光漫反射（彻底消除塑料白圆斑）
	float silk_sheen = smoothstep(0.74, 0.95, s_silk * 0.70 + s_fine * 0.30) * (1.0 - freeze_amount) * 0.14;
	vec3 ice_c = mix(vec3(0.74, 0.86, 0.96), foam_col, clamp(foam * 0.72 + 0.18, 0.0, 1.0));
	col = mix(col, ice_c, freeze_amount);

	// 更长的顶端与两侧羽化（侧边小水帘不再像平直切开的塑料片）
	float top_fade = smoothstep(0.0, 0.17, v_fall_t + (s_broad - 0.5) * 0.08);
	float side_fade = 1.0 - smoothstep(0.56, 1.00, side_dist + (s_broad - 0.5) * 0.32 + (s_silk - 0.5) * 0.18);
	float bot_fade = 1.0 - smoothstep(0.88, 1.00, v_fall_t);

	ALBEDO = col;
	EMISSION = col * mix(0.11, 0.09, freeze_amount) + foam_col * (foam * 0.14 + silk_sheen);
	ROUGHNESS = mix(0.46, 0.48, freeze_amount);
	METALLIC = 0.0;
	SPECULAR = 0.08;
	ALPHA = clamp((0.68 + foam * 0.30) * top_fade * side_fade * mix(0.82, 1.0, bot_fade), 0.0, 0.94);
}
