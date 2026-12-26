shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

// 《麦穗之旅》手绘水粉风 · 呼吸脉动炽热炭床与余烬 Shader
// 表现焦黑木炭、白灰边缘与随微风呼吸明暗的橘红裂纹余烬

uniform vec3 ash_color : source_color = vec3(0.22, 0.19, 0.17);
uniform vec3 char_color : source_color = vec3(0.09, 0.08, 0.08);
uniform vec3 ember_hot_color : source_color = vec3(1.0, 0.42, 0.08);
uniform vec3 ember_core_color : source_color = vec3(1.0, 0.82, 0.28);
uniform float ember_radius : hint_range(0.1, 2.0) = 0.62;
uniform float pulse_speed : hint_range(0.2, 4.0) = 1.65;
uniform float glow_strength : hint_range(0.5, 5.0) = 2.8;

varying vec3 v_local_pos;
varying vec3 v_col;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	v_local_pos = VERTEX;
	v_col = COLOR.rgb;
}

void fragment() {
	float r = length(v_local_pos.xz);
	float heat_zone = clamp(1.0 - smoothstep(ember_radius * 0.25, ember_radius, r), 0.0, 1.0);

	// 多尺度炭块裂纹
	float n1 = noise2(v_local_pos.xz * 7.5 + vec2(1.3, 2.7));
	float n2 = noise2(v_local_pos.xz * 18.0 + vec2(5.1, 0.9));
	float crack = smoothstep(0.42, 0.78, abs(n1 - 0.5) * 2.0 + (n2 - 0.5) * 0.45);
	float ember_mask = (1.0 - crack) * heat_zone;

	// 随微风缓慢呼吸的余烬明暗脉动
	float breath = 0.76 + 0.24 * sin(TIME * pulse_speed + n1 * 5.2) + 0.10 * cos(TIME * pulse_speed * 2.1 + r * 6.0);
	float glow = clamp(ember_mask * breath, 0.0, 1.0);

	vec3 base = mix(ash_color, char_color, smoothstep(0.25, 0.75, n1)) * mix(vec3(1.0), v_col, 0.45);
	vec3 em_col = mix(ember_hot_color, ember_core_color, smoothstep(0.55, 0.95, glow * heat_zone));

	ALBEDO = base;
	EMISSION = em_col * glow * glow_strength;
	ROUGHNESS = 0.96;
	METALLIC = 0.0;
	SPECULAR = 0.04;
}
