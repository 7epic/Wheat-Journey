shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// 《麦穗之旅》电影级手绘丁达尔体积光束 Shader
// 柔和斜射阳光光柱 + 动态光幕呼吸 + 视角边缘羽化 + 近距自动消隐，无硬边片感
uniform vec3 beam_color : source_color = vec3(1.0, 0.91, 0.68);
uniform float beam_intensity : hint_range(0.0, 1.5) = 0.24;
uniform float shimmer_speed : hint_range(0.0, 2.0) = 0.28;
uniform float seed_offset : hint_range(0.0, 100.0) = 0.0;
uniform float near_fade_start : hint_range(1.0, 30.0) = 7.0;
uniform float near_fade_end : hint_range(2.0, 50.0) = 18.0;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// UV.x: 0..1 横向光柱宽度, UV.y: 0(底部地面) -> 1(高空光源)
	float edge_x = sin(UV.x * PI);
	edge_x = pow(max(edge_x, 0.0), 1.65);

	// 顶部与底部柔滑衰减，避免光柱切地或切天
	float fade_bot = smoothstep(0.0, 0.28, UV.y);
	float fade_top = smoothstep(1.0, 0.62, UV.y);
	float vert_fade = fade_bot * fade_top;

	// 多频柔和光幕条纹（模拟穿过树冠与云隙的束状阳光）
	float t = TIME * shimmer_speed + seed_offset;
	float ray_a = 0.5 + 0.5 * sin(UV.x * 13.0 + t * 0.65 + UV.y * 1.4);
	float ray_b = 0.5 + 0.5 * sin(UV.x * 23.0 - t * 0.42 + seed_offset * 1.7);
	float ray_band = mix(0.55, 1.0, ray_a * 0.65 + ray_b * 0.35);

	// 视角掠射角消隐：防止侧看光片时出现生硬纸片感
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float ndv = abs(dot(normalize(v_world_nrm), view_dir));
	float angle_fade = smoothstep(0.08, 0.52, ndv);

	// 相机贴近时平滑淡出，绝不遮挡人物特写
	float cam_dist = distance(CAMERA_POSITION_WORLD, v_world_pos);
	float dist_fade = smoothstep(near_fade_start, near_fade_end, cam_dist);

	// 呼吸微闪烁
	float breath = 0.86 + 0.14 * sin(t * 0.85 + seed_offset);

	float alpha = edge_x * vert_fade * ray_band * angle_fade * dist_fade * breath * beam_intensity;
	ALBEDO = beam_color * alpha;
	ALPHA = clamp(alpha, 0.0, 0.85);
}
