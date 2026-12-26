shader_type spatial;
render_mode blend_mix, depth_draw_never, depth_test_disabled, cull_front, unshaded, fog_disabled;

// 《麦穗之旅》彩铅绘本风 · 近处 3D 空间体积积云 Shader (V2 高精蓬松菜花积云版)
// 挂载在单位立方体 BoxMesh (1×1×1) 上，通过节点 scale 决定云团真实 3D 尺度；
// 采用域扭曲 + 4 层 Billow/Worley 菜花积云噪声 + 36 步顺滑光线步进，彻底消除圆盘叠层与边缘噪点。

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

uniform vec3 sun_dir = vec3(0.45, 0.52, -0.72);
uniform vec3 cloud_lit_color : source_color = vec3(1.18, 1.14, 1.07);
uniform vec3 cloud_shadow_color : source_color = vec3(0.48, 0.62, 0.82);
uniform vec3 sun_glow_color : source_color = vec3(1.06, 0.95, 0.78);
uniform vec3 haze_color : source_color = vec3(0.72, 0.84, 0.94);

uniform float density_mult : hint_range(0.1, 6.0) = 2.85;
uniform float coverage : hint_range(0.1, 1.0) = 0.74;
uniform float noise_scale : hint_range(1.0, 8.0) = 3.2;
uniform float drift_speed : hint_range(0.0, 0.5) = 0.036;
uniform float cloud_seed : hint_range(0.0, 100.0) = 1.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.98;
uniform float fog_fade_start : hint_range(20.0, 260.0) = 140.0;
uniform float fog_fade_end : hint_range(80.0, 420.0) = 340.0;

float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	// 五次平滑插值（C2 连续），彻底杜绝网格棱角与条纹
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);

	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

// 菜花状蓬松鼓包 FBM（3 层优化版，保留积云翻涌轮廓并省去高频冗余）
float billow_fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.52;

	float n1 = value_noise3(p);
	float b1 = 1.0 - abs(n1 * 2.0 - 1.0);
	v += a * mix(n1, b1 * b1, 0.52);

	p = p * 2.04 + vec3(7.1, 13.4, 3.9);
	a *= 0.50;
	float n2 = value_noise3(p);
	float b2 = 1.0 - abs(n2 * 2.0 - 1.0);
	v += a * mix(n2, b2, 0.62);

	p = p * 2.11 + vec3(11.3, 4.7, 17.2);
	a *= 0.48;
	float n3 = value_noise3(p);
	float b3 = 1.0 - abs(n3 * 2.0 - 1.0);
	v += a * mix(n3, b3, 0.58);

	return clamp((v - 0.14) * 1.62, 0.0, 1.0);
}

// 太阳自阴影专用 2 层轻量 FBM（省去细碎高频与域扭曲，云体明暗体积感不变）
float billow_fbm2_fast(vec3 p) {
	float n1 = value_noise3(p);
	float b1 = 1.0 - abs(n1 * 2.0 - 1.0);
	float v = 0.58 * mix(n1, b1 * b1, 0.52);

	p = p * 2.04 + vec3(7.1, 13.4, 3.9);
	float n2 = value_noise3(p);
	float b2 = 1.0 - abs(n2 * 2.0 - 1.0);
	v += 0.32 * mix(n2, b2, 0.62);
	return clamp((v - 0.14) * 1.68, 0.0, 1.0);
}

float eval_cloud_lobe_shape(vec3 wp, vec3 lp, vec3 seed_trig, float warp_y) {
	float s1 = seed_trig.x;
	float c1 = seed_trig.y;
	float s2 = seed_trig.z;

	vec3 p0 = (wp - vec3(0.02 * s1, 0.02, 0.0)) / vec3(0.30, 0.28, 0.29);
	vec3 p1 = (wp - vec3(-0.22, -0.08, 0.05 * s1)) / vec3(0.24, 0.20, 0.24);
	vec3 p2 = (wp - vec3(0.23, -0.07, -0.05 * c1)) / vec3(0.25, 0.21, 0.24);
	vec3 p3 = (wp - vec3(0.06 * s1, 0.19, 0.03 * c1)) / vec3(0.20, 0.23, 0.21);
	vec3 p4 = (wp - vec3(-0.13 * c1, 0.13, -0.04 * s1)) / vec3(0.18, 0.20, 0.19);
	vec3 p5 = (wp - vec3(0.16 * s2, 0.10, 0.06 * c1)) / vec3(0.17, 0.18, 0.18);
	vec3 p6 = (wp - vec3(-0.34, -0.13, -0.02 * s2)) / vec3(0.17, 0.13, 0.18);

	float l0 = clamp(1.0 - dot(p0, p0), 0.0, 1.0);
	float l1 = clamp(1.0 - dot(p1, p1), 0.0, 1.0);
	float l2 = clamp(1.0 - dot(p2, p2), 0.0, 1.0);
	float l3 = clamp(1.0 - dot(p3, p3), 0.0, 1.0);
	float l4 = clamp(1.0 - dot(p4, p4), 0.0, 1.0);
	float l5 = clamp(1.0 - dot(p5, p5), 0.0, 1.0);
	float l6 = clamp(1.0 - dot(p6, p6), 0.0, 1.0);

	float shape = max(
		max(max(l0, l1 * 0.92), max(l2 * 0.92, l3 * 0.96)),
		max(max(l4 * 0.90, l5 * 0.88), l6 * 0.78)
	);
	float base_cut = -0.28 + warp_y * 0.08;
	shape *= smoothstep(base_cut - 0.09, base_cut + 0.14, lp.y);
	return shape;
}

// 局部 [-0.5, 0.5]^3 内的蓬松吉卜力积云造型场（主步进）
float eval_cloud_density(vec3 lp, vec3 seed_trig, vec3 drift) {
	vec3 box_edge = smoothstep(0.50, 0.34, abs(lp));
	float box_mask = box_edge.x * box_edge.y * box_edge.z;
	if (box_mask <= 0.001) {
		return 0.0;
	}

	vec3 np_base = lp * vec3(1.55, 1.05, 1.35) * (noise_scale * 0.88);
	vec3 warp_p = np_base * 0.62 + drift * 0.7;
	float wx = value_noise3(warp_p + vec3(1.7, 9.2, 3.1)) - 0.5;
	float wz = value_noise3(warp_p + vec3(4.1, 14.6, 6.7)) - 0.5;
	float wy = (wx - wz) * 0.65;
	vec3 wp = lp + vec3(wx, wy, wz) * vec3(0.16, 0.13, 0.14);

	float shape = eval_cloud_lobe_shape(wp, lp, seed_trig, wy);
	if (shape <= 0.02) {
		return 0.0;
	}

	float n_main = billow_fbm3(np_base + drift);
	float n_fine = value_noise3(np_base * 2.85 + drift * 1.35 + vec3(5.2, 1.9, 8.4));

	float cov_bias = mix(0.62, 0.36, coverage);
	float eroded = shape - (1.0 - n_main) * cov_bias * (1.15 - shape * 0.45);
	eroded -= (1.0 - n_fine) * 0.14 * (1.0 - clamp(eroded * 2.2, 0.0, 1.0));

	float dens = smoothstep(0.02, 0.28, eroded);
	return dens * box_mask;
}

// 太阳自阴影轻量采样（跳过域扭曲与细碎侵蚀，仅 2 次 3D 噪声）
float eval_cloud_shadow_density(vec3 lp, vec3 seed_trig, vec3 drift) {
	vec3 box_edge = smoothstep(0.50, 0.34, abs(lp));
	float box_mask = box_edge.x * box_edge.y * box_edge.z;
	if (box_mask <= 0.001) {
		return 0.0;
	}
	float shape = eval_cloud_lobe_shape(lp, lp, seed_trig, 0.0);
	if (shape <= 0.02) {
		return 0.0;
	}
	vec3 np_base = lp * vec3(1.55, 1.05, 1.35) * (noise_scale * 0.88);
	float n_main = billow_fbm2_fast(np_base + drift);
	float cov_bias = mix(0.62, 0.36, coverage);
	float eroded = shape - (1.0 - n_main) * cov_bias * (1.15 - shape * 0.45);
	return smoothstep(0.02, 0.28, eroded) * box_mask;
}

vec2 intersect_unit_box(vec3 ro, vec3 rd) {
	vec3 inv_d = 1.0 / (rd + vec3(1e-6));
	vec3 t0 = (-vec3(0.5) - ro) * inv_d;
	vec3 t1 = (vec3(0.5) - ro) * inv_d;
	vec3 tmin = min(t0, t1);
	vec3 tmax = max(t0, t1);
	float t_near = max(max(tmin.x, tmin.y), tmin.z);
	float t_far = min(min(tmax.x, tmax.y), tmax.z);
	return vec2(t_near, t_far);
}

float hg_phase(float cos_theta, float g) {
	float g2 = g * g;
	return (1.0 - g2) / (4.0 * 3.14159265 * pow(max(0.05, 1.0 + g2 - 2.0 * g * cos_theta), 1.5));
}

varying vec3 v_ro_l;
varying vec3 v_frag_l;
varying vec3 v_sdir_l;
varying vec3 v_cam_w;
varying vec3 v_frag_w;

void vertex() {
	mat4 inv_model = inverse(MODEL_MATRIX);
	v_cam_w = INV_VIEW_MATRIX[3].xyz;
	v_frag_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_ro_l = (inv_model * vec4(v_cam_w, 1.0)).xyz;
	v_frag_l = VERTEX;
	v_sdir_l = normalize((inv_model * vec4(normalize(sun_dir), 0.0)).xyz);
}

void fragment() {
	vec3 ray_w = v_frag_w - v_cam_w;
	float back_dist_w = length(ray_w);
	vec3 rd_w = ray_w / max(back_dist_w, 1e-4);

	// 场景深度缓冲还原世界距离（适配 Forward+ Reverse-Z）
	float raw_depth = texture(depth_tex, SCREEN_UV).r;
	float scene_dist_w = 10000.0;
	if (raw_depth > 0.00001) {
		vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
		vec4 view_pos = INV_PROJECTION_MATRIX * ndc;
		view_pos.xyz /= max(abs(view_pos.w), 1e-5);
		scene_dist_w = length(view_pos.xyz);
	}

	vec3 rd_l_raw = v_frag_l - v_ro_l;
	float back_dist_l = length(rd_l_raw);
	vec3 rd_l = rd_l_raw / max(back_dist_l, 1e-5);
	float world_per_local = back_dist_w / max(back_dist_l, 1e-5);

	vec2 hit = intersect_unit_box(v_ro_l, rd_l);
	float t_start = max(hit.x, 0.0);
	float scene_t_l = scene_dist_w / max(world_per_local, 1e-5);
	float t_end = min(hit.y, scene_t_l);

	if (t_end <= t_start + 0.001) {
		discard;
	}

	vec3 sdir_w = normalize(sun_dir);
	vec3 sdir_l = normalize(v_sdir_l);
	vec3 seed_trig = vec3(sin(cloud_seed * 1.73), cos(cloud_seed * 2.41), sin(cloud_seed * 3.17 + 1.2));
	vec3 drift = vec3(cloud_seed * 3.7 + TIME * drift_speed, TIME * drift_speed * 0.14, cloud_seed * 2.1);

	// 20 步顺滑体积步进 + 交错抖动（配合轻量 2 步自阴影，算力大幅下降且保持蓬松感）
	const int STEPS = 20;
	float march_l = t_end - t_start;
	float step_l = march_l / float(STEPS);

	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float t = t_start + step_l * (0.20 + 0.65 * jitter);

	float cos_theta = dot(rd_w, sdir_w);
	float forward_scatter = mix(hg_phase(cos_theta, 0.56), hg_phase(cos_theta, -0.18), 0.36);
	float silver_lining = clamp(forward_scatter * 1.9, 0.0, 1.15);

	vec3 accum_light = vec3(0.0);
	float transmittance = 1.0;

	for (int i = 0; i < STEPS; i++) {
		if (transmittance < 0.025) {
			break;
		}
		vec3 lp = v_ro_l + rd_l * t;
		float dens = eval_cloud_density(lp, seed_trig, drift);
		if (dens > 0.006) {
			// 2 步轻量太阳自阴影（等效光学厚度补偿，保持原云腹明暗对比）
			float sun_occ = 0.0;
			vec3 sp1 = lp + sdir_l * 0.10;
			if (all(lessThan(abs(sp1), vec3(0.5)))) {
				sun_occ += eval_cloud_shadow_density(sp1, seed_trig, drift) * 1.85;
			}
			vec3 sp2 = lp + sdir_l * 0.24;
			if (all(lessThan(abs(sp2), vec3(0.5)))) {
				sun_occ += eval_cloud_shadow_density(sp2, seed_trig, drift) * 1.35;
			}

			// 双层 Beer-Lambert 多重散射，云体柔软通透不发死灰
			float beer_direct = exp(-sun_occ * 1.10 * density_mult);
			float beer_multi = exp(-sun_occ * 0.34 * density_mult);
			float beer = max(beer_direct, beer_multi * 0.52);
			float powder = 1.0 - exp(-dens * 2.8);
			float light_e = clamp(beer * mix(0.76, 1.24, powder), 0.0, 1.25);

			// 奶油暖白受光云冠 -> 柔桃暖灰过渡 -> 清透天青云腹
			float h_lit = smoothstep(-0.26, 0.28, lp.y);
			float lit_fac = clamp(light_e * 0.58 + h_lit * 0.46, 0.0, 1.0);
			vec3 mid_warm = mix(cloud_shadow_color, cloud_lit_color, 0.55) + vec3(0.04, 0.015, -0.02);
			vec3 col = mix(cloud_shadow_color, mid_warm, smoothstep(0.08, 0.52, lit_fac));
			col = mix(col, cloud_lit_color, smoothstep(0.46, 0.90, lit_fac));
			col += sun_glow_color * silver_lining * beer_direct * 0.22;

			float step_alpha = 1.0 - exp(-dens * step_l * 4.8 * density_mult);
			accum_light += col * step_alpha * transmittance;
			transmittance *= (1.0 - step_alpha);
		}
		t += step_l;
	}

	float final_alpha = clamp((1.0 - transmittance) * opacity, 0.0, 1.0);
	if (final_alpha < 0.01) {
		discard;
	}

	vec3 final_col = accum_light / max(1.0 - transmittance, 0.001);

	float mid_dist_w = ((t_start + t_end) * 0.5) * world_per_local;
	float fog_t = smoothstep(fog_fade_start, fog_fade_end, mid_dist_w) * 0.18;
	final_col = mix(final_col, haze_color, fog_t);

	float depth_margin_w = max(scene_dist_w - (t_start * world_per_local), 0.0);
	float soft_depth = smoothstep(0.0, 4.5, depth_margin_w);

	ALBEDO = final_col;
	ALPHA = final_alpha * soft_depth;
}
