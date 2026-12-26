shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

// 《麦穗与爱情》V3 溪流手绘游鱼 Shader
// 1) GPU 顶点 S 形生物游动摆尾（头部稳、中后段与分叉尾鳍自然波浪摆动）
// 2) 水下阳光焦散微光 + 平衡印象派手绘上色（透过半透溪水清晰灵动可见）
uniform float swim_speed : hint_range(0.5, 16.0) = 6.2;
uniform float sway_amp : hint_range(0.0, 0.14) = 0.055;
uniform float phase_offset : hint_range(0.0, 62.8) = 0.0;
uniform float underwater_glow : hint_range(0.0, 1.0) = 0.42;
uniform vec3 water_tint : source_color = vec3(0.28, 0.66, 0.84);
uniform float water_depth_mix : hint_range(0.0, 0.6) = 0.16;

varying vec3 v_col;
varying vec3 v_wpos;
varying float v_dorsal;

void vertex() {
	v_col = COLOR.rgb;
	v_dorsal = clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0);

	// 鱼头朝 +Z，鱼尾朝 -Z：从鱼鳃后方到尾尖平滑递增 S 形游动振幅
	float tail_t = clamp((0.18 - VERTEX.z) / 0.54, 0.0, 1.0);
	float cycle = TIME * swim_speed + phase_offset;
	float s_wave = sin(cycle - tail_t * 4.4) * sway_amp * pow(tail_t, 1.40);
	// 鱼头微小反向平衡摇摆
	float head_nod = sin(cycle + 1.2) * (sway_amp * 0.14) * (1.0 - tail_t);
	VERTEX.x += s_wave + head_nod;

	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// 水下轻柔焦散光斑（沿水流缓缓波动，让鱼背在阳光下闪耀绘本光泽）
	float c1 = sin(v_wpos.x * 7.2 + v_wpos.z * 5.4 + TIME * 3.1);
	float c2 = cos(v_wpos.x * 5.1 - v_wpos.z * 6.8 + TIME * 2.4);
	float caustic = smoothstep(0.35, 0.92, c1 * c2 * 0.5 + 0.5) * v_dorsal;

	// 补偿上方半透钴蓝溪水层对暖色的吸收：强化锦鲤赤金/朱红/银白色相，不二次叠蓝，透水依然鲜亮！
	vec3 vivid = pow(max(v_col, vec3(0.001)), vec3(1.22)) * 1.48;
	vec3 col = mix(vivid, water_tint * 1.10, water_depth_mix * 0.35);
	col *= 1.0 + caustic * 0.26;

	ALBEDO = col;
	EMISSION = col * (underwater_glow * (0.68 + 0.42 * v_dorsal)) + vec3(1.0, 0.94, 0.72) * caustic * 0.24;
	ROUGHNESS = 0.38;
	METALLIC = 0.0;
	SPECULAR = 0.38;
}
