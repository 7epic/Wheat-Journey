shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// 《麦穗之旅》手绘水粉绘本风 · 动态立体篝火火焰 Shader
// 驱动多层有机火舌网格摇曳、滚动侵蚀出吉卜力手绘火形，并呈乳黄->暖橘->朱红温度层次

uniform vec3 core_color : source_color = vec3(1.0, 0.96, 0.72);
uniform vec3 mid_color : source_color = vec3(1.0, 0.56, 0.14);
uniform vec3 outer_color : source_color = vec3(0.88, 0.22, 0.06);
uniform float emission_boost : hint_range(0.5, 4.0) = 1.95;
uniform float sway_strength : hint_range(0.0, 0.35) = 0.11;
uniform float flame_speed : hint_range(0.5, 6.0) = 2.6;
uniform float seed_offset : hint_range(0.0, 50.0) = 0.0;
uniform float layer_alpha : hint_range(0.1, 1.0) = 0.92;

varying float v_height;
varying vec2 v_uv;
varying vec3 v_world_nrm;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 3; i++) {
		v += a * noise2(p);
		p = p * 2.12 + vec2(5.7, 9.3);
		a *= 0.48;
	}
	return v;
}

void vertex() {
	v_uv = UV;
	// UV.y = 0 在底部，1 在火尖
	float h = clamp(UV.y, 0.0, 1.0);
	v_height = h;

	float t = TIME * flame_speed + seed_offset;
	float sway_mask = pow(h, 1.45);
	float wx = sin(t * 2.1 + h * 4.5) * 0.65 + cos(t * 3.7 + h * 7.2) * 0.35;
	float wz = cos(t * 1.9 + h * 4.1 + 1.3) * 0.65 + sin(t * 3.3 + h * 6.4) * 0.35;
	float pulse = 1.0 + 0.09 * sin(t * 4.2 - h * 3.0);

	VERTEX.x = VERTEX.x * pulse + wx * sway_strength * sway_mask;
	VERTEX.z = VERTEX.z * pulse + wz * sway_strength * sway_mask;
	VERTEX.y *= 1.0 + 0.08 * sin(t * 3.4 + seed_offset) * h;

	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float h = v_height;
	float t = TIME * flame_speed + seed_offset;

	// 向上高速滚动的火焰噪声，雕刻出跳动的舌状边缘
	vec2 nuv = vec2(v_uv.x * 3.2 + sin(h * 4.0 - t * 1.4) * 0.22, h * 2.4 - t * 1.15);
	float n = fbm2(nuv);
	float n_fine = noise2(nuv * 2.3 + vec2(2.4, -t * 0.9));

	// 底部饱满、顶部逐级收尖并被噪声侵蚀出分离的小火舌
	float shape = (1.0 - smoothstep(0.18, 0.98, h)) * 1.15 + (n - 0.46) * 0.72 + (n_fine - 0.5) * 0.24;
	// 手绘风格化较利落的柔边（非模糊烟雾感）
	float mask = smoothstep(0.16, 0.42, shape);
	// 底部柔和落地过渡
	mask *= smoothstep(0.0, 0.09, h);
	if (mask < 0.02) {
		discard;
	}

	// 视角掠射柔化，避免立体片穿帮
	float fresnel = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge_soft = smoothstep(0.05, 0.42, fresnel);

	// 温度色带：火芯亮奶油黄 -> 中焰暖橘 -> 尖端朱红
	float temp = clamp(1.0 - h * 0.95 + (n - 0.5) * 0.38, 0.0, 1.0);
	vec3 col = mix(outer_color, mid_color, smoothstep(0.12, 0.56, temp));
	col = mix(col, core_color, smoothstep(0.54, 0.90, temp));

	ALBEDO = col * emission_boost;
	ALPHA = clamp(mask * mix(0.65, 1.0, edge_soft) * layer_alpha, 0.0, 1.0);
}
