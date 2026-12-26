shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx;

// 《麦穗之旅》彩铅绘本风 · 天空滑翔飞鸟群 Shader（GPU 顶点振翅 + 清晰手绘剪影）
uniform vec3 bird_body_color : source_color = vec3(0.96, 0.94, 0.88);
uniform vec3 bird_wingtip_color : source_color = vec3(0.18, 0.24, 0.34);
uniform float flap_speed : hint_range(1.0, 12.0) = 5.6;
uniform float flap_amp : hint_range(0.0, 0.65) = 0.34;
uniform float phase_offset : hint_range(0.0, 62.8) = 0.0;

varying float v_wing_t;
varying float v_body_z;

void vertex() {
	float wing_dist = abs(VERTEX.x);
	v_wing_t = clamp(wing_dist * 1.15, 0.0, 1.0);
	v_body_z = VERTEX.z;
	// 周期性振翅 + 滑翔停顿（扇翅数下后舒展双翼滑翔）
	float cycle = TIME * flap_speed + phase_offset;
	float glide_env = 0.28 + 0.72 * smoothstep(-0.25, 0.55, sin(cycle * 0.16 + phase_offset));
	float flap = sin(cycle) * flap_amp * glide_env;
	// 翼尖略滞后于内翼，形成柔顺的弧形扇动
	float lag = sin(cycle - wing_dist * 0.9) * flap_amp * 0.22 * glide_env;
	VERTEX.y += (flap + lag) * pow(wing_dist, 1.18) - 0.09 * wing_dist * wing_dist;
}

void fragment() {
	// 机身奶油白 + 翼尖/尾羽深靛青，在蓝天和白云前都清晰可读
	float tip_mask = smoothstep(0.42, 0.92, v_wing_t);
	float tail_mask = smoothstep(-0.18, -0.46, v_body_z) * 0.65;
	vec3 col = mix(bird_body_color, bird_wingtip_color, clamp(max(tip_mask, tail_mask), 0.0, 1.0));
	ALBEDO = col;
	EMISSION = col * 0.16;
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
}
