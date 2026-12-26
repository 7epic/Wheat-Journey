shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx;

// 《麦穗与爱情》V4 瀑布潭无缝手绘水彩涟漪水池 Shader
// 彻底取代平涂青色圆饼：同心扩散的沸腾白沫环 + 群青天青清澈水波 + 四周及下游羽化无缝汇入溪流！
uniform vec3 deep_slate_col : source_color = vec3(0.14, 0.38, 0.76);
uniform vec3 teal_wash_col  : source_color = vec3(0.22, 0.64, 0.82);
uniform vec3 foam_col       : source_color = vec3(0.99, 0.98, 0.94);
uniform vec3 bank_shade_col : source_color = vec3(0.18, 0.28, 0.54);
uniform float flow_speed    : hint_range(0.0, 3.0) = 1.15;
uniform float freeze_amount : hint_range(0.0, 1.0) = 0.0;

varying vec2 v_local_uv;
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
	v_local_uv = UV; // [0..1] across pool; impact core near (0.5, 0.32)
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * flow_speed * (1.0 - freeze_amount);
	vec2 dp = (UV - vec2(0.5, 0.34)) * 2.0;
	float r = length(dp);
	VERTEX.y += sin(r * 14.0 - t * 4.5) * 0.022 * exp(-r * 1.4) * (1.0 - freeze_amount);
}

void fragment() {
	float t = TIME * flow_speed * (1.0 - freeze_amount * 0.92);
	vec2 p = (v_local_uv - vec2(0.5, 0.34)) * vec2(2.0, 2.2);
	float r = length(p);
	float ang = atan(p.y, p.x);

	// 有机扭曲的同心撞击白沫波纹（绝不是死板圆圈！）
	float n_turb = snoise2(v_wpos.xz * 0.85 - vec2(0.0, t * 0.65));
	float n_fine = snoise2(v_wpos.xz * 2.40 + vec2(sin(ang) * 0.4, -t * 1.15));
	float r_warp = r + (n_turb - 0.5) * 0.32 + (n_fine - 0.5) * 0.14;

	// 1) 与溪水统一色调的群青/天青深水潭基底
	float depth_t = clamp(1.0 - r_warp * 0.72, 0.0, 1.0);
	float brush_t = snoise2(vec2(v_wpos.x * 0.95, v_wpos.z * 0.55 + t * 0.25));
	vec3 water_c = mix(deep_slate_col, teal_wash_col, smoothstep(0.22, 0.74, depth_t * 0.60 + brush_t * 0.40));
	// 外缘水岸带靛青影
	water_c = mix(water_c, bank_shade_col, smoothstep(0.58, 0.95, r_warp) * 0.45);

	// 2) 瀑底沸腾白沫心 + 向外层层扩散的蕾丝涟漪白环
	float boil_core = (1.0 - smoothstep(0.16, 0.52, r_warp)) * smoothstep(0.28, 0.70, n_fine * 0.6 + n_turb * 0.4);
	float ring_wave = sin(r_warp * 19.0 - t * 4.2) * 0.5 + 0.5;
	float ripple_rings = smoothstep(0.68, 0.90, ring_wave + (n_fine - 0.5) * 0.30) * exp(-r_warp * 1.35) * smoothstep(0.10, 0.26, r_warp);
	float lace_spray = smoothstep(0.68, 0.88, n_fine) * exp(-r_warp * 1.55) * 0.65;
	float foam = clamp(max(boil_core * 0.95, max(ripple_rings * 0.82, lace_spray)), 0.0, 1.0);

	vec3 col = mix(water_c, foam_col, foam);
	vec3 ice_c = mix(vec3(0.76, 0.87, 0.98), foam_col, clamp(foam * 0.72 + 0.22, 0.0, 1.0));
	col = mix(col, ice_c, freeze_amount);

	// 柔和羽化边缘（四周与岩石、下游与溪水丝滑交融，绝无硬直线与青色圆饼感！）
	vec2 oval_d = (v_local_uv - vec2(0.5, 0.50)) * vec2(2.0, 2.0);
	float bound = length(oval_d) + (n_turb - 0.5) * 0.24;
	float edge_alpha = 1.0 - smoothstep(0.62, 0.98, bound);
	float base_alpha = clamp(0.62 + foam * 0.34, 0.58, 0.95);

	ALBEDO = col;
	EMISSION = col * mix(0.20, 0.14, freeze_amount) + foam_col * foam * 0.22;
	ROUGHNESS = mix(0.26, 0.42, freeze_amount);
	METALLIC = 0.0;
	SPECULAR = 0.36;
	ALPHA = base_alpha * edge_alpha;
}
